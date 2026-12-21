-- Only automated capture lookups use this queue. The server's mute reply has no command ID.
local Rules=require('src.core.Rules')
local Q={}
local commands={points=true,turfs=true,pointinfo=true,turfinfo=true}
local queue,outstanding,recent={},{},{}
local next_send=0
local RESPONSE_WINDOW=5
local MUTE_SECONDS=14
local MAX_RETRIES=2
-- The generic mute reply needs unambiguous command order. A turf dialog,
-- however, is identifiable even if another chat line was sent in between.
local turf_request

function Q.is_lookup(name) return commands[name]==true end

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

function Q.tick(send)
    if not queue[1] and not turf_request then return end
    local now=os.clock()
    if turf_request and turf_request.deadline and now>=turf_request.deadline then
        remove(outstanding,'turfs')
        turf_request.deadline=nil
        retry(turf_request,now)
    end
    if not queue[1] then return end
    if now<next_send then return end
    local index,entry
    for i,item in ipairs(queue) do
        if item.due<=now and (not entry or item.due<entry.due
            or (item.due==entry.due and item.retries>0 and entry.retries==0)) then
            index,entry=i,item
        end
    end
    if not entry then return end
    if sampGetGamestate()~=3 or not sampIsLocalPlayerSpawned() or isPauseMenuActive()
        or sampIsChatInputActive() or sampIsDialogActive() then return end
    expire(now)
    table.remove(queue,index)
    entry.at=now
    recent[entry.name]=now
    outstanding[#outstanding+1]=entry
    if entry.name=='turfs' then
        turf_request=entry
        entry.page,entry.total=1,nil
        entry.deadline=now+(entry.retries==0 and 6 or MUTE_SECONDS)
        entry.mute_seen=nil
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
    if title=='{FFA500}Horizon Roleplay Points' then answered('points') end
end

-- Only advance a hidden list once per valid page. A late reply can still
-- cancel a queued retry, including while chat or a dialog blocks sending.
function Q.turf_page(page,total,valid,manual)
    local request=turf_request
    -- The server accepted /turfs, so a later mute belongs to a different
    -- command. Keep watching for missing pages independently of that.
    remove(outstanding,'turfs')
    if not valid then return false end
    if manual or not request then
        answered('turfs')
        turf_request=nil
        return false
    end
    if page~=request.page or (request.total and request.total~=total) then return false end
    if page==total then
        answered('turfs')
        turf_request=nil
        return false
    end
    request.page,request.total=page+1,total
    if request.deadline then request.deadline=math.max(request.deadline,os.clock()+6) end
    return true
end

function Q.message(text)
    local now=os.clock()
    expire(now)
    if not outstanding[1] and not queue[1] and not turf_request then return end
    local plain=Rules.trim(Rules.strip(text)):gsub('^%[%d%d:%d%d:%d%d%]%s*','')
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
