-- A script reload creates a fresh Lua state. Carry only the current session's
-- overlay data, and acknowledge the new version only after initialization.
local Config=require('src.core.Config')
local Package=require('src.core.Package')
local Rules=require('src.core.Rules')
local json=require('dkjson')
local ffi=require('ffi')
local H={}
local record='config/Leone Menu/menu-update.json'
local backup='config/Leone Menu/LeoneMenu.previous.lua'
pcall(ffi.cdef,'unsigned long __stdcall GetCurrentProcessId(void);')
local function pid() return tonumber(ffi.C.GetCurrentProcessId()) end
local function read_record()
    local state=json.decode(Config.read(record) or '')
    return type(state)=='table' and state or {}
end

function H.prepare(from,to,points,turfs,vehicle)
    return Config.save(record,{from=from,to=to,process=pid(),at=os.time(),points=points,turfs=turfs,vehicle=vehicle})
end

function H.resume(version)
    local s=read_record()
    if s.to==version and s.process==pid() and type(s.at)=='number'
        and math.abs(os.time()-s.at)<=60 and type(s.from)=='string' and Rules.newer(version,s.from)
        and sampIsLocalPlayerSpawned() and sampGetGamestate()==3 then
        return s
    end
end

function H.announce(version)
    local s=read_record()
    if s.announced==version then return end
    -- Updaters through 1.2.1 wrote a rollback file but no handoff record.
    local previous=s.to==version and s.from or s.announced
    if not previous then
        local old=Config.read(backup)
        previous=old and old:match('script_version%("([%d%.]+)"%)')
    end
    Config.save(record,{announced=version})
    if type(previous)=='string' and previous:match('^%d+%.%d+%.%d+$') and Rules.newer(version,previous) then
        msg('Updated from {FFFFFF}'..previous..' {6DFB6D}to '..version..'{FFFFFF}.')
        if Package.note then sampAddChatMessage('    {BCD3ED}'..Package.note,-1) end
    end
end

function H.snapshot(rows,war)
    local state={rows={}}
    for name,row in pairs(rows) do
        state.rows[name]={owner=row.owner,hours=row.hours,known=row.known}
    end
    if not war.refresh_timer:is_paused() then
        state.active={name=war.name,captured_by=war.captured_by,time_left=war.time_left}
    end
    return state
end

function H.restore(state,rows,points,start)
    if type(state)~='table' or type(state.rows)~='table' then return false end
    local received=false
    for name,row in pairs(state.rows) do
        if type(name)=='string' and type(row)=='table' and type(row.owner)=='string' and type(row.hours)=='number' then
            if points then rows[name]={name=name} end
            if rows[name] then
                -- Older bundles snapshot every turf, including blank neutral placeholders.
                local known=points or row.known==true or row.hours>0 or Rules.strip(row.owner)~='Neutral'
                rows[name].owner,rows[name].hours,rows[name].known=row.owner,row.hours,known
                if known then received=true end
            end
        end
    end
    local active=state.active
    if type(active)=='table' and type(active.name)=='string' and (rows[active.name] or (points and Rules.point_code(active.name)))
        and type(active.captured_by)=='string'
        and type(active.time_left)=='number' then
        start(active.name,active.captured_by,active.time_left)
    end
    return received
end
return H
