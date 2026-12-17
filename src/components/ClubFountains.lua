-- GTA SA 1.0 US. Only change the per-sound volume of a verified fountain.
-- No hooks, object removal, script commands or edits to shared audio banks.
local ffi = require('ffi')
local Rules = require('src.core.Rules')
local Club = {}
local locations = {
    {-821.6867,1125.1521,3103.8391},
    {-791.1249,1133.6056,3103.1042},
    {-790.8207,1114.2433,3103.1042},
    {-812.4325,1156.5051,3105.6021},
    {-811.9148,1149.3838,3105.0142},
}
local RADIUS, SILENCE = 6, -100
local MANAGER, COUNT = 0xB62CB0, 300
local FIRE_VTABLE = 0x85AA94
-- GTA's uppercase name keys. water_hydrant uses the same two sounds.
local FOUNTAIN, TIMED_FOUNTAIN = 0xE728F508, 0x2B42C688

local function nearest(s)
    local best, distance = nil, RADIUS * RADIUS
    for i,p in ipairs(locations) do
        local d = (s.x-p[1])^2 + (s.y-p[2])^2 + (s.z-p[3])^2
        if d <= distance then best, distance = i, d end
    end
    return best
end

-- Check both PlayWaterSounds calls, the manager's array offset/count, in-use
-- check and stride, the volume load in CalculateVolume and the FX vtable.
function Club.supported()
    return ffi.os == 'Windows' and ffi.abi('32bit') and readMemory
        and readMemory(0x4DD30A,4,false) == MANAGER
        and readMemory(0x4DD374,4,false) == MANAGER
        and readMemory(0x4F040C,4,false) == 0x012CBB04
        and readMemory(0x4F0412,4,false) == 0x586F3966
        and readMemory(0x4F041F,4,false) == 0x4B74C783
        and readMemory(0x4EFA1D,2,false) == 0x1446
        and readMemory(FIRE_VTABLE,4,false) == 0x4DCF60
end

-- Only the 300 fixed CAESound records are accessed directly. Copy the
-- transient effect and blueprint from this process so a stale pointer fails
-- the check instead of being dereferenced by LuaJIT.
function Club.bind(pool)
    local Sound = ffi.typeof([[
        struct {
            int16_t bank, id;
            uint32_t owner, physical;
            int32_t event;
            float client, volume, rolloff, speed, variance, x, y, z;
            uint8_t reserved[38];
            uint16_t flags, active;
            uint8_t tail[26];
        }
    ]])
    assert(ffi.sizeof(Sound)==0x74 and ffi.offsetof(Sound,'volume')==0x14
        and ffi.offsetof(Sound,'active')==0x58)
    local sounds = ffi.cast(ffi.typeof('$*',Sound),pool)
    ffi.cdef[[
        int __stdcall ReadProcessMemory(void*,const void*,void*,size_t,size_t*);
    ]]
    local read = ffi.C.ReadProcessMemory
    local self = ffi.cast('void*',-1)
    local fx, key = ffi.new('uint32_t[65]'), ffi.new('uint32_t[1]')
    local function effect(s, i)
        -- CAEFireAudioEntity is embedded at FxSystem + 0x7C. Require
        -- both back-references, including the correct sound of the pair.
        local base = s.owner - 0x7C
        if base < 0x10000 or read(self,ffi.cast('void*',base),fx,ffi.sizeof(fx),nil)==0
            or fx[0x7C/4] ~= FIRE_VTABLE or fx[0x100/4] ~= base
            or fx[(s.event==3 and 0xF8 or 0xFC)/4] ~= pool+i*0x74
            or fx[2] < 0x10000 then return end
        if read(self,ffi.cast('void*',fx[2]+8),key,4,nil)==0 then return end
        return key[0], ffi.cast('uint8_t*',fx)[0x50] == 1
    end

    local muted, reported = {}, {}
    local function update(i, inside)
        local s, saved = sounds[i], muted[i]
        if s.active~=1 or not ((s.bank==2 and s.id==3 and s.event==3)
            or (s.bank==0 and s.id==0 and s.event==4)) then
            muted[i]=nil
            return
        end
        local location = inside and nearest(s)
        if saved and (s.owner~=saved.owner or s.event~=saved.event or s.volume~=SILENCE) then
            muted[i], saved = nil, nil -- GTA can reuse a slot between frames.
        end
        if saved and location then return end
        if not saved and (not location or not (s.volume>SILENCE and s.volume<100)) then return end
        local name, stopped = effect(s,i)
        if saved then
            if name==saved.name and not stopped then s.volume=saved.volume end
            muted[i]=nil
        elseif name==FOUNTAIN or name==TIMED_FOUNTAIN then
            muted[i]={owner=s.owner,event=s.event,name=name,volume=s.volume}
            s.volume=SILENCE
            if not reported[location] then
                reported[location]=true
                print(('[Leone Menu] Maximus Club fountain %d muted at %.2f, %.2f, %.2f'):format(location,s.x,s.y,s.z))
            end
        end
    end
    return function(inside)
        if inside then
            for i=0,COUNT-1 do update(i,true) end
        else
            for i in pairs(muted) do update(i,false) end
        end
    end
end

function Club.register(events, enabled)
    local scan, inside
    local function leave()
        if inside then scan(false); inside=false end
    end
    events:register('PED_TICK',function(x,y,z)
        return inside or (enabled[0] and z and Rules.in_maximus_club(x,y,z))
    end,function(x,y,z)
        if not enabled[0] or not z or not Rules.in_maximus_club(x,y,z)
            or sampGetGamestate()~=3 or not sampIsLocalPlayerSpawned() then return leave() end
        if scan==nil then
            local ok, handler = pcall(function()
                if Club.supported() then return Club.bind(MANAGER+4) end
            end)
            scan=ok and handler or false
            if not scan then print('[Leone Menu] Maximus Club fountain mute unavailable on this GTA audio layout.') end
        end
        if scan then inside=true; scan(true) end
    end)
    events:register('SERVER_CONNECTED',function() return inside end,leave)
    addEventHandler('onScriptTerminate',function(scr)
        if scr==thisScript() then leave() end
    end)
end

return Club
