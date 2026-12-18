-- Only automated capture lookups use this queue. The server's mute reply has no command ID.
local Rules=require('src.core.Rules')
local Q={}
local commands={points=true,turfs=true,pointinfo=true,turfinfo=true}
local queue,outstanding,recent={},{},{}
local next_send=0
local RESPONSE_WINDOW=5
local MUTE_SECONDS=14
local MAX_RETRIES=2

local function remove(list,name)
    for i,entry in ipairs(list) do
        if entry.name==name then return table.remove(list,i) end
    end
end

function Q.enqueue(name)
    if not commands[name] then return false end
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
    next_send=0
    Q.enqueue('points')
    Q.enqueue('turfs')
end

local function expire(now)
    while outstanding[1] and now-outstanding[1].at>=RESPONSE_WINDOW do
        table.remove(outstanding,1)
    end
end

function Q.tick(send)
    if not queue[1] then return end
    local now=os.clock()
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
    next_send=now+1
    send(entry.name)
end

function Q.other_send(name)
    -- An unrelated command or chat line makes the next generic rejection ambiguous.
    -- Leave its warning visible. Never replay a player's command.
    outstanding={}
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
    if title=='{FFA500}Horizon Roleplay Points' then answered('points')
    elseif title:match('^%{FFA500%}Horizon Roleplay Turfs %- %{FFFFFF%}Page %d+/%d+$') then answered('turfs') end
end

function Q.message(text)
    local now=os.clock()
    expire(now)
    if not outstanding[1] and not queue[1] then return end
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
        if not failed then return end
        -- Each rejection gets its own deadline. Never move a previous retry.
        if failed.retries<MAX_RETRIES then
            failed.retries=failed.retries+1
            failed.due=now+MUTE_SECONDS
            for _,item in ipairs(queue) do
                if item.retries==0 and item.due<=now then item.due=failed.due end
            end
            queue[#queue+1]=failed
        end
        return false
    end
end
return Q
