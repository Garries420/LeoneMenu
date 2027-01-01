-- Only automated capture lookups use this queue. The server's mute reply has no command ID.
local Rules=require('src.core.Rules')
local Q={}
local commands={points=true,turfs=true,pointinfo=true,turfinfo=true}
local queue,outstanding,recent={},{},{}
local next_send=0
local RESPONSE_WINDOW=5
local MUTE_SECONDS=14
local MAX_RETRIES=2
local MAX_LIST_WAIT=6
local LIST_GAP=5
local refreshes,points_due={},nil
local points_received,points_rtt=false,nil
-- SA-MP can report a spawned player before Horizon has even shown Login.
-- Only gate a fresh connection. A mid-game script reload has no new welcome.
local login_wait,clear_since
local CONNECT_FALLBACK=10
local LOGIN_FALLBACK=2

local function login_ready()
    login_wait,clear_since=nil,nil
end

local function blocked()
    clear_since=nil
end

-- A fast points reply gives us a live estimate of dialog latency. Stay
-- conservative if there's no sample, or if the server is responding slowly.
local function list_wait(sample)
    if not sample then return MAX_LIST_WAIT end
    return math.min(MAX_LIST_WAIT,math.max(2,4*sample))
end
-- The generic mute reply needs unambiguous command order. A turf dialog,
-- however, is identifiable even if another chat line was sent in between.
local turf_request

function Q.is_lookup(name) return commands[name]==true end

-- Keep future checks separate from the send queue. A dialog received before
-- a scheduled refresh must not cancel it. Nearby events can share one pair.
local function schedule_refresh(due)
    for i,at in ipairs(refreshes) do
        if math.abs(at-due)<LIST_GAP then
            refreshes[i]=math.min(at,due)
            return
        end
        if due<at then table.insert(refreshes,i,due);return end
    end
    refreshes[#refreshes+1]=due
end

function Q.after_capture()
    schedule_refresh(os.clock()+10)
end

function Q.ready_during_load(name)
    -- The list comes from the same server as /points, independent of streamed
    -- map objects. Only use this shortcut after a points reply this session.
    return name=='turfs' and points_received
end

local function remove(list,name)
    for i,entry in ipairs(list) do
        if entry.name==name then return table.remove(list,i) end
    end
end

function Q.enqueue(name)
    if not commands[name] then return false end
    if name=='turfs' and turf_request then return true end
    -- Several zones or zero-hour rows can request the same information at once.
    local now=os.clock()
    if recent[name] and now-recent[name]<RESPONSE_WINDOW then return true end
    local due=now
    for _,entry in ipairs(queue) do
        if entry.name==name then return true end
        -- A fresh lookup during a known mute can wait without provoking another warning.
        if entry.retries>0 and now<entry.due then due=now+MUTE_SECONDS end
    end
    queue[#queue+1]={name=name,retries=0,due=due}
    return true
end

function Q.connect()
    queue,outstanding,recent={},{},{}
    refreshes,points_due={},nil
    login_wait,clear_since=CONNECT_FALLBACK,nil
    points_received,points_rtt=false,nil
    turf_request=nil
    next_send=0
    Q.enqueue('points')
    Q.enqueue('turfs')
end

local function expire(now)
    while outstanding[1] and now-outstanding[1].at>=RESPONSE_WINDOW do
        table.remove(outstanding,1)
    end
end

local function retry(entry,due)
    if entry.retries>=MAX_RETRIES then
        if entry.name=='turfs' then
            turf_request=nil
            print('[Leone Menu] Turf list incomplete after three attempts. Use /turfs to refresh.')
        end
        return
    end
    entry.retries=entry.retries+1
    entry.due=due
    queue[#queue+1]=entry
end

function Q.tick(send,loading)
    if not queue[1] and not turf_request and not refreshes[1] and not points_due then return end
    local now=os.clock()
    if points_due and now>=points_due and not (turf_request and turf_request.mute_seen) then
        Q.enqueue('points')
        points_due=nil
    end
    if refreshes[1] and now>=refreshes[1] then Q.enqueue('turfs') end
    if turf_request and turf_request.deadline and now>=turf_request.deadline then
        remove(outstanding,'turfs')
        turf_request.deadline=nil
        retry(turf_request,now)
    end
    if not queue[1] then return end
    if now<next_send then return end
    local index,entry
    for i,item in ipairs(queue) do
        if item.due<=now and (not loading or Q.ready_during_load(item.name))
            and (not entry or item.due<entry.due
            or (item.due==entry.due and item.retries>0 and entry.retries==0)) then
            index,entry=i,item
        end
    end
    if not entry then return blocked() end
    if sampGetGamestate()~=3 then return blocked() end
    if not sampIsLocalPlayerSpawned() then return blocked() end
    if isPauseMenuActive() then return blocked() end
    if sampIsChatInputActive() then return blocked() end
    if sampIsDialogActive() then return blocked() end
    if login_wait then
        -- Normally the welcome releases both queued lookups on the next frame.
        -- If another script consumes the chat line, count only time spent
        -- spawned with no dialog open. Never count time typing a password.
        clear_since=clear_since or now
        if now-clear_since<login_wait then return end
        login_ready()
    end
    expire(now)
    table.remove(queue,index)
    entry.at=now
    recent[entry.name]=now
    outstanding[#outstanding+1]=entry
    if entry.name=='turfs' then
        -- Measure the gap from the actual send, even if a dialog delayed it.
        if points_due and entry.mute_seen then points_due=now+LIST_GAP end
        if refreshes[1] and refreshes[1]<=now then
            repeat table.remove(refreshes,1) until not refreshes[1] or refreshes[1]>=now+LIST_GAP
            points_due=now+LIST_GAP
        end
        turf_request=entry
        entry.page,entry.total=1,nil
        entry.deadline=now+(entry.retries==0 and list_wait(points_rtt) or MUTE_SECONDS)
        entry.mute_seen,entry.incomplete=nil,nil
    end
    next_send=now+1
    send(entry.name)
end

function Q.other_send(name)
    -- An unrelated command or chat line makes the next generic rejection ambiguous.
    -- Leave its warning visible. Never replay a player's command.
    outstanding={}
    if name=='turfs' then turf_request=nil end
    if commands[name] then
        -- A manual attempt can replace an unsent lookup, but only a successful
        -- answer should cancel a failed lookup's scheduled retry.
        for i,item in ipairs(queue) do
            if item.name==name and item.retries==0 then table.remove(queue,i);break end
        end
    end
end

local function answered(name)
    remove(outstanding,name)
    remove(queue,name)
end

function Q.dialog(title)
    if type(title)~="string" then return end
    if Rules.trim(Rules.strip(title)):lower()=='login' then
        login_wait,clear_since=LOGIN_FALLBACK,nil
        return
    end
    if title=='{FFA500}Horizon Roleplay Points' then
        login_ready()
        points_received=true
        local elapsed=recent.points and os.clock()-recent.points
        if elapsed and elapsed>=0 and elapsed<=MAX_LIST_WAIT then points_rtt=elapsed end
        -- A late points reply can still shorten the initial no-sample timeout.
        -- Never pull a mute retry forward or interfere with a page in progress.
        local r=turf_request
        if points_rtt and r and r.page==1 and r.retries==0 and r.deadline and not r.mute_seen then
            r.deadline=math.min(r.deadline,r.at+list_wait(points_rtt))
        end
        answered('points')
    end
end

-- Only advance a hidden list once per expected page. A late reply can still
-- cancel a queued retry, including while chat or a dialog blocks sending.
function Q.turf_page(page,total,valid,manual)
    local request=turf_request
    -- The server accepted /turfs, so a later mute belongs to a different
    -- command. Keep watching for missing pages independently of that.
    remove(outstanding,'turfs')
    if manual or not request then
        if valid then
            answered('turfs')
            turf_request=nil
        end
        return false
    end
    if page~=request.page or (request.total and request.total~=total) then return false end
    -- Even an unreadable first page must not prevent a usable second page
    -- from arriving. Keep the existing bounded recovery for incomplete lists.
    if not valid then request.incomplete=request.incomplete or page end
    if page==total then
        if request.incomplete then return false end
        answered('turfs')
        turf_request=nil
        return false
    end
    request.page,request.total=page+1,total
    if not request.mute_seen then
        local now=os.clock()
        local delay=list_wait(math.max(points_rtt or 0,now-request.at))
        if not request.deadline then
            -- A delayed page arrived while the retry was still queued.
            -- Give the next page time to cancel it before starting over.
            request.due=math.max(request.due,now+delay)
        elseif request.retries==0 then request.deadline=now+delay
        else request.deadline=math.max(request.deadline,now+delay) end
    end
    return true
end

function Q.message(text)
    local now=os.clock()
    expire(now)
    local plain=Rules.trim(Rules.strip(text)):gsub('^%[%d%d:%d%d:%d%d%]%s*','')
    if plain:match('^Sign the check to receive your paycheck%.?$')
        or plain:match('^You have 5 minutes to sign the check before it becomes invalid%.?$') then
        schedule_refresh(now+30)
    end
    if not login_wait and not outstanding[1] and not queue[1] and not turf_request then return end
    if login_wait then
        if plain:match('^Welcome to Horizon Roleplay,%s+.+%.$') then
            login_ready()
        elseif plain:match('^Family MOTD:%s*%S') then
            login_ready()
        end
    end
    if plain=='Point Info:' or plain=='No family has capped the point or the point is not ready to be capped.' then
        answered('pointinfo')
    elseif plain=='Turf Info:' or plain=='Nobody is attempting to capture any turfs or no turfs are available for capture yet.' then
        answered('turfinfo')
    elseif plain:match('^%* .- | Capper: .- | .-: .- | Time left: ') then
        local name=plain:match('^%* (.-) | Capper:')
        answered(Rules.point_code(name) and 'pointinfo' or 'turfinfo')
    elseif plain=='You are muted from submitting commands right now.'
        or plain:match('^You have been muted automatically for spamming%. Please wait %d+ seconds and try again%.$') then
        local failed=table.remove(outstanding,1)
        -- With an intervening command the warning stays visible, but don't
        -- let the missing-list timeout fire in the middle of that mute.
        if turf_request and turf_request.deadline and not turf_request.mute_seen then
            turf_request.mute_seen=true
            turf_request.deadline=now+MUTE_SECONDS
        end
        if not failed then return end
        -- Each rejection gets its own deadline. Never move a previous retry.
        if failed==turf_request then failed.deadline=nil end
        for _,item in ipairs(queue) do
            if item.retries==0 and item.due<=now then item.due=now+MUTE_SECONDS end
        end
        retry(failed,now+MUTE_SECONDS)
        return false
    end
end
return Q
