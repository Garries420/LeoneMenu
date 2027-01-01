-- LEONE_MENU_BUNDLE
-- Leone Menu is built on Sputnik by Kev and Futurestunt. Modified by Garry.
package.preload['upmimgui'] = function() return require('leone.upmimgui') end

package.preload['src.components.AcceptVest'] = function()
-- Module: F:\2025\EDrive\dev\luapack\src\components\AcceptVest.lua

local carboneum = require("src.core.Config")
local fa = require("fAwesome7")
local imgui = require("upmimgui")

local Colors = require("src.core.Colors")
local MainWindow = require("src.ui.MainWindow")
local Overlay = require("src.ui.Overlay")
local Player = require("src.utils.Player")
local shared = require("src.shared")
local Timer = require("src.core.Timer")
local Rules = require("src.core.Rules")
local VestRules=require('src.core.VestRules')

local ACCEPT_VEST = {
    DEFAULT_PRICE = 200,
    MIN_ARMOUR_THRESHOLD = 50.0,
    MAX_PLAYER_DISTANCE = 5.5,
    RETRY_TIMER_SECONDS = 2,
}

local CONFIG_PATH = "config/Leone Menu/acceptvest.json"

local default_data = {
    accept_below = imgui.new.int(50),
    manual = {enabled=imgui.new.bool(true),keys={}},
    should_disable_after_point = imgui.new.bool(true),
    overlay = Overlay.setup_overlay_defaults(
        true,
        0.015,
        0.595,
        14,
        6,
        1,
        2,
        true,
        { 0, 0, 0, 0.588 },
        true,
        { 0, 0, 0, 0.588 }
    ),
}

local _config = default_data

local _accept_vest_state = {
    is_enabled = imgui.new.bool(false),
    retry_timer = Timer.new(imgui.new.int(ACCEPT_VEST.RETRY_TIMER_SECONDS)),
    pending_offer_from_id = -1,
    pending_offer_nickname = "No-one",
    pending_offer_price = ACCEPT_VEST.DEFAULT_PRICE,
}

local _auto_faid = {
    is_enabled = imgui.new.bool(false),
    next_use_at = nil,
}

local function _use_auto_faid()
    if not _auto_faid.is_enabled[0] or not _auto_faid.next_use_at
        or os.clock() < _auto_faid.next_use_at
        or sampGetGamestate() ~= 3 or not sampIsLocalPlayerSpawned()
        or getCharHealth(PLAYER_PED) <= 0 then
        return
    end
    _auto_faid.next_use_at = nil
    sampSendChat('/faid')
end

local function _set_auto_faid(enabled)
    _auto_faid.is_enabled[0] = enabled
    _auto_faid.next_use_at = enabled and os.clock() or nil
    _use_auto_faid()
end

local function _set_pending_offer(from_id, price)
    _accept_vest_state.pending_offer_from_id = from_id
    _accept_vest_state.pending_offer_price = price

    if from_id == -1 or not sampIsPlayerConnected(from_id) then
        _accept_vest_state.pending_offer_nickname = "No-one"
        return
    end

    _accept_vest_state.pending_offer_nickname = sampGetPlayerNickname(from_id)
end

local function _handle_ped_tick(x, y, z)
    _use_auto_faid()
    if not VestRules.can_accept() then _set_pending_offer(-1,ACCEPT_VEST.DEFAULT_PRICE);return end
    if not _accept_vest_state.is_enabled[0] then
        return
    end

    if _accept_vest_state.pending_offer_from_id == -1 then
        return
    end

    if not _accept_vest_state.retry_timer:is_ready() then
        return
    end

    if _accept_vest_state.pending_offer_price ~= ACCEPT_VEST.DEFAULT_PRICE then
        return
    end

    if getPlayerMoney(PLAYER_HANDLE) < ACCEPT_VEST.DEFAULT_PRICE then
        return
    end

    if getCharArmour(PLAYER_PED) >= _config.accept_below[0] then
        return
    end

    if isCharPlayingAnim(PLAYER_PED, "KILL_Knife_Ped_Die") then
        return
    end

    local found, id = Player:get_closest_player_id(
        ACCEPT_VEST.MAX_PLAYER_DISTANCE,
        { function(id) return id == _accept_vest_state.pending_offer_from_id end }
    )

    if not found then
        return
    end

    _accept_vest_state.retry_timer:trigger()
    sampSendChat("/accept bodyguard")
end

local function _register_event_handlers()

    shared.event_handler:register(
        'SERVER_MESSAGE',
        function(_, text)
            if not _auto_faid.is_enabled[0] then return false end
            local message = text:gsub('{%x%x%x%x%x%x}', ''):match('^%s*(.-)%s*$')
            return message == 'Your first aid kit no longer takes effect.'
                or message == 'Your first aid kit has been stopped, because you were damaged by another player.'
        end,
        function(_, text)
            if text:find('damaged by another player', 1, true) then
                _auto_faid.next_use_at = os.clock() + 15
            else
                _auto_faid.next_use_at = _auto_faid.next_use_at or os.clock()
                _use_auto_faid()
            end
        end
    )

    shared.event_handler:register('SERVER_CONNECTED', function() return true end, function()
        _set_auto_faid(false)
    end)

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            if color == Colors.LIGHTBLUE then
                local player_name, price = text:match(
                    "^%* Bodyguard (.-) wants to protect you for %$(%d+), type %/accept bodyguard to accept%.$"
                )
                if player_name and price then
                    return { player_name, tonumber(price) }
                end
            end
            return false
        end,
        function(player_name, price)
            if not VestRules.can_accept() then _set_pending_offer(-1,ACCEPT_VEST.DEFAULT_PRICE);return end
            local raw_name = player_name:gsub(" ", "_")
            local player_id = Player:get_player_id_by_name(raw_name)

            if not player_id then
                return
            end

            _set_pending_offer(player_id, price)
            _accept_vest_state.retry_timer:trigger()

            if _accept_vest_state.is_enabled[0]
                and getCharArmour(PLAYER_PED) < _config.accept_below[0]
                and not isCharPlayingAnim(PLAYER_PED, "KILL_Knife_Ped_Die")
                and getPlayerMoney(PLAYER_HANDLE) >= ACCEPT_VEST.DEFAULT_PRICE
                and price == ACCEPT_VEST.DEFAULT_PRICE
            then
                sampSendChat("/accept bodyguard")
            end
        end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            if color == Colors.LIGHTBLUE then
                return text:match("^%* You accepted the protection for %$%d+ from .-%.$") ~= nil
            end
            return false
        end,
        function()
            _set_pending_offer(-1, ACCEPT_VEST.DEFAULT_PRICE)
        end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            if color == Colors.YELLOW
                and (_accept_vest_state.is_enabled[0] or _auto_faid.is_enabled[0])
                and _config.should_disable_after_point[0]
            then
                local point, captured_by = text:match("^.- has taken control of (.-) for (.-)%.$")
                if point and captured_by and point:lower():match("^the ") then
                    return true
                end
            end
            return false
        end,
        function()
            local vest_enabled = _accept_vest_state.is_enabled[0]
            local faid_enabled = _auto_faid.is_enabled[0]
            _accept_vest_state.is_enabled[0] = false
            _set_auto_faid(false)
            local label = vest_enabled and 'Auto Accept Vest' or 'Auto First Aid'
            if vest_enabled and faid_enabled then label = 'Auto Accept Vest and Auto First Aid' end
            shared.notification:show(
                label .. " disabled as the point is over.",
                shared.notification.types.INFO
            )
        end
    )

    shared.event_handler:register(
        "PLAYER_QUIT",
        function(player_id, reason)
            return _accept_vest_state.pending_offer_from_id == player_id
        end,
        function()
            _set_pending_offer(-1, ACCEPT_VEST.DEFAULT_PRICE)
        end
    )

    shared.event_handler:register(
        "PLAYER_JOIN",
        function(player_id, color, is_npc, nick)
            return select(2, sampGetPlayerIdByCharHandle(PLAYER_PED)) == player_id
        end,
        function()
            _set_pending_offer(-1, ACCEPT_VEST.DEFAULT_PRICE)
        end
    )

    shared.event_handler:register(
        "PED_TICK",
        function(x, y, z) return { x, y, z } end,
        _handle_ped_tick
    )
end

local function _register_commands()
    sampRegisterChatCommand('afaid', function()
        _set_auto_faid(not _auto_faid.is_enabled[0])
        msg(string.format('Auto First Aid has been %s{FFFFFF}.',
            _auto_faid.is_enabled[0] and '{00FF00}enabled' or '{FF0000}disabled'))
    end)
    sampRegisterChatCommand(
        "av",
        function()
            _accept_vest_state.is_enabled[0] = not _accept_vest_state.is_enabled[0]

            msg(string.format(
                "Auto Accept Vest has been %s{FFFFFF}.",
                _accept_vest_state.is_enabled[0] and "{00FF00}enabled" or "{FF0000}disabled"
            ))
        end
    )
end

local AcceptVest = {}

function AcceptVest:get_pending_offer()
    if _accept_vest_state.pending_offer_from_id==-1 then return nil end
    return {id=_accept_vest_state.pending_offer_from_id,name=_accept_vest_state.pending_offer_nickname,price=_accept_vest_state.pending_offer_price}
end

function AcceptVest:get_offer_sender_name()
    return _accept_vest_state.pending_offer_nickname
end

function AcceptVest:register()
    carboneum.load(CONFIG_PATH, _config)
    VestRules.register()

    _register_event_handlers()
    _register_commands()

    shared.hotkey_manager:register('manual_accept_vest',_config.manual.keys,function()
        if _config.manual.enabled[0] and VestRules.can_accept() then
            sampSendChat('/accept bodyguard')
        end
    end)
    shared.event_handler:register('HOSPITAL_ADMITTED',function()return true end,function()
        _set_pending_offer(-1,ACCEPT_VEST.DEFAULT_PRICE)
    end)
end

function AcceptVest:get_config()
    return _config
end

function AcceptVest:get_overlay_config()
    return _config.overlay
end

function AcceptVest:save_config()
    return carboneum.save(CONFIG_PATH, _config)
end

function AcceptVest:render_ui_settings()
    local H=require('src.ui.Helpers')
    imgui.DrawChild('Accept Vest',function(width)
        H.toggle('Automatically accept vest offers priced at $200 - /av','accept_vest',_accept_vest_state.is_enabled,width)
        imgui.Separator()
        local faid_tip = 'Uses /faid immediately, then again as soon as the current first aid kit wears off.\nWaits 15 seconds if another player damages you.\nStops when the point is over with the point-completion stop enabled.'
        if H.toggle('Automatically use faid - /afaid', 'auto_faid', _auto_faid.is_enabled, width, faid_tip) then
            _set_auto_faid(_auto_faid.is_enabled[0])
        end
        if imgui.IsItemHovered() then imgui.SetTooltip('%s', faid_tip) end
        imgui.Separator()
        imgui.Text('Accept if vest is below');imgui.SameLine(width-120);imgui.SetNextItemWidth(120)
        imgui.InputInt('##accept_below',_config.accept_below);_config.accept_below[0]=math.max(0,math.min(100,_config.accept_below[0]))
        imgui.Separator()
        H.toggle('Manual Accept','manual_accept_enable',_config.manual.enabled,width)
        imgui.Separator()
        H.bind('Manually accept vest','manual_accept_vest',_config.manual,width)
        imgui.Separator()
        H.toggle('Automatically stop accepting vest offers upon point completion','disable_after_point',_config.should_disable_after_point,width)
        imgui.Separator()
        H.toggle('Show offered-by overlay','offered_by',_config.overlay.display,width)
    end)
end
return AcceptVest

end

package.preload['src.components.AutoVest'] = function()
-- Module: F:\2025\EDrive\dev\luapack\src\components\AutoVest.lua

local carboneum = require("src.core.Config")
local fa = require("fAwesome7")
local imgui = require("upmimgui")
local keys = require("game.keys")

local Updates = require("src.core.Updates")
local skin_feed = require('src.components.VestSkinFeed').new()
local H = require("src.ui.Helpers")
local Rules = require("src.core.Rules")
local Editor = require("src.ui.AllianceEditor")
local EventEditor = require("src.ui.EventVestEditor")
local Colors = require("src.core.Colors")
local MainWindow = require("src.ui.MainWindow")
local Overlay = require("src.ui.Overlay")
local Player = require("src.utils.Player")
local shared = require("src.shared")
local Timer = require("src.core.Timer")
local VestRules=require('src.core.VestRules')

local COMMAND_MODE = {
    NORMAL = 0,
    DD = 1,
}
local OFFER_REPLY_SECONDS=3

local VESTER_MODE = { AUTOMATIC = 0, MANUAL = 1, URL = 2, EVENTS = 3 }
-- Keep the existing saved URL value while displaying Events before URL.
local mode_order={[0]=0,1,3,2}
local mode_selection=imgui.new.int(0)

local CONFIG_PATH = "config/Leone Menu/autovest.json"

local default_data = {
    is_enabled = imgui.new.bool(true),
    command_mode = {
        current = imgui.new.int(COMMAND_MODE.NORMAL),
        intervals = {
            [COMMAND_MODE.NORMAL] = imgui.new.int(13),
            [COMMAND_MODE.DD] = imgui.new.int(7),
        },
    },
    vester_mode = imgui.new.int(VESTER_MODE.AUTOMATIC),
    skin_url = '',
    event_targets = {names={},skins={}},
    offer_if_armor_below = imgui.new.int(48),
    groups = {},
    aim = {keys={}},
    overlay = Overlay.setup_overlay_defaults(
        true,
        0.015,
        0.56,
        14,
        6,
        1,
        2,
        true,
        { 0, 0, 0, 0.588 },
        true,
        { 0, 0, 0, 0.588 }
    ),
}
default_data.overlay.only_show_during_countdown = imgui.new.bool(false)

local _config = default_data

local _auto_vest_state = {
    timers = {
        [COMMAND_MODE.NORMAL] = Timer.new(_config.command_mode.intervals[COMMAND_MODE.NORMAL]),
        [COMMAND_MODE.DD] = Timer.new(_config.command_mode.intervals[COMMAND_MODE.DD]),
    },
    last_vest_recipient_name = "None",
    pending = nil,
    cooldown_until = 0,
    next_offer_at = 0,
    aim_request = nil,
}

local _ui_state = {
    input_fields = {
        friend = "",
        skins = "",
    },
}

local function _get_active_timer()
    return _auto_vest_state.timers[_config.command_mode.current[0]]
end

local function _aim_is_held()
    return is_aiming() or (not isCharInAnyCar(PLAYER_PED) and isButtonPressed and isButtonPressed(PLAYER_HANDLE,keys.player.LOCKTARGET))
end
local function _process_aim_request()
    local request=_auto_vest_state.aim_request
    if not request then return end
    local function cancel()_auto_vest_state.aim_request=nil end
    if not VestRules.can_offer(true) or sampGetGamestate()~=3 or is_cursor_active()
        or sampIsChatInputActive() or sampIsDialogActive() or isPauseMenuActive()
        or MainWindow:is_open() or (isGameWindowForeground and not isGameWindowForeground())
        or not sampIsPlayerConnected(request.id) or sampGetPlayerNickname(request.id)~=request.name then
        cancel();return
    end
    if _aim_is_held()then request.released_at=nil;return end
    request.released_at=request.released_at or os.clock()
    -- Let the released aim state reach SA-MP before sending the guard command.
    if os.clock()-request.released_at<0.1 then return end
    local connected,ped=sampGetCharHandleBySampPlayerId(request.id)
    if not connected or not doesCharExist(ped) then cancel();return end
    local x,y,z=getCharCoordinates(PLAYER_PED)
    local tx,ty,tz=getCharCoordinates(ped)
    cancel()
    if not is_within_distance_3d(x,y,z,tx,ty,tz,Player.VEST_RANGE)then return end
    _get_active_timer():set_temp_interval(3)
    sampSendChat(string.format('/guard %d 200',request.id))
end

local function matches_target(skin,id)
    local mode=_config.vester_mode[0]
    if mode==VESTER_MODE.AUTOMATIC then return Updates.is_alliance(skin) end
    if mode==VESTER_MODE.URL then return skin_feed.skins[skin]==true end
    if mode==VESTER_MODE.EVENTS then
        return EventEditor.matches(_config.event_targets,skin,sampGetPlayerNickname(id))
    end
    if mode==VESTER_MODE.MANUAL then
        for _,group in ipairs(_config.groups) do
            for _,id in ipairs(group.skins) do if id==skin then return true end end
        end
    end
    return false
end

local function _find_closest_valid_player(attempt)

    if _aim_is_held() then
        return nil
    end

    local local_pos_x, local_pos_y, local_pos_z = getCharCoordinates(PLAYER_PED)
    local max_dist = Player.VEST_RANGE
    local closest, retry = nil, nil
    local connected,local_id=sampGetPlayerIdByCharHandle(PLAYER_PED)

    local function is_valid_player(player, id)
        if (connected and id==local_id) or player==PLAYER_PED or not doesCharExist(player)
            or sampIsPlayerPaused(id) or isCharPlayingAnim(player,'KILL_Knife_Ped_Die') then return false end

        if not matches_target(getCharModel(player),id) then return false end

        local health=sampGetPlayerHealth(id)
        if health<=0 then return false end

        local armor = sampGetPlayerArmor(id)
        if armor > _config.offer_if_armor_below[0] then
            return false
        end

        local x, y, z = getCharCoordinates(player)
        if not is_within_distance_3d(x, y, z, local_pos_x, local_pos_y, local_pos_z, max_dist) then
            return false
        end

        return {
            player_id = id,
            distance = math.sqrt((x - local_pos_x) ^ 2 + (y - local_pos_y) ^ 2 + (z - local_pos_z) ^ 2),
            armor = armor,
            health = health,
            ped = player
        }
    end

    for id = 0, sampGetMaxPlayerId(true) do
        if sampIsPlayerConnected(id) then
            local ok, ped = sampGetCharHandleBySampPlayerId(id)

            if ok then
                local player_data = is_valid_player(ped, id)

                if player_data then
                    if attempt and id==attempt.id and sampGetPlayerNickname(id)==attempt.name then
                        retry=player_data
                    elseif not closest then
                        closest = player_data
                    else
                        local cmd_mode = _config.command_mode.current[0]
                        local diff1 = math.abs(player_data.armor - 50)
                        local diff2 = math.abs(closest.armor - 50)
                        local replace = false

                        if cmd_mode == COMMAND_MODE.NORMAL then
                            if diff1 > diff2 + 5 then
                                replace = true
                            elseif math.abs(diff1 - diff2) <= 5 then
                                if player_data.health < closest.health or
                                    (player_data.health == closest.health and player_data.distance < closest.distance) then
                                    replace = true
                                end
                            end
                        elseif player_data.distance < closest.distance then
                            replace = true
                        end

                        if replace then
                            closest = player_data
                        end
                    end
                end
            end
        end
    end

    return closest or retry
end

local function _handle_ped_tick()
    local state=_auto_vest_state
    if not VestRules.can_offer(false) then state.attempt=nil;return end
    local now=os.clock()
    local attempt=state.attempt
    if now<state.next_offer_at or (attempt and now<attempt.reply_by) then return end

    -- Only consider alternatives once the previous attempt's reply window
    -- has expired. The original still has to pass the current selection filters.
    local target = _find_closest_valid_player(attempt)
    if not target then
        return
    end

    _get_active_timer():set_temp_interval(OFFER_REPLY_SECONDS)

    local cmd_mode = _config.command_mode.current[0]
    local command = cmd_mode == COMMAND_MODE.NORMAL and "guard" or "guardnear"

    state.attempt={id=target.player_id,name=sampGetPlayerNickname(target.player_id),mode=cmd_mode,reply_by=now+OFFER_REPLY_SECONDS}
    sampSendChat(string.format("/%s %d 200", command, target.player_id))
end

local function _register_event_handlers()
    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            return color == Colors.LIGHTBLUE and
                text == "* You are now a Bodyguard, type /help to see your new commands."
        end,
        function()
            _auto_vest_state.timers[COMMAND_MODE.NORMAL]:resume()
        end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(_, text)
            return Rules.trim(Rules.strip(text)) == "You are not a bodyguard."
        end,
        function()
            _auto_vest_state.timers[COMMAND_MODE.NORMAL]:pause()
            local attempt=_auto_vest_state.attempt
            if attempt and attempt.mode==COMMAND_MODE.NORMAL then _auto_vest_state.attempt=nil end
            local now=os.clock()
            if not _auto_vest_state.last_job_warning or now-_auto_vest_state.last_job_warning>=5 then
                _auto_vest_state.last_job_warning=now
                -- Group the final highlights to keep the entire message within SA-MP's 144-byte limit.
                sampAddChatMessage('[Leone Menu] {FFFFFF}You dont have {33CCFF}bodyguard job{FFFFFF}, switch to {33CCFF}DD mode in /leone or get to Ganton Gym and change job',0xFF1E3348)
            end
        end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(_, text)
            local name=Rules.trim(Rules.strip(text)):match('^%* You offered protection to (.-) for %$%d[%d,]*%.$')
            return name and {name}
        end,
        function(player_name)
            local state=_auto_vest_state
            local attempt=state.attempt
            local raw_name=player_name:gsub(' ','_')
            local timer=_get_active_timer()
            if attempt and attempt.name:lower()==raw_name:lower() then
                timer=state.timers[attempt.mode]
                state.attempt=nil
            end
            _auto_vest_state.last_vest_recipient_name = player_name
            _auto_vest_state.pending={name=player_name,id=Player:get_player_id_by_name(raw_name),price=200}
            timer:trigger()
            local until_time=os.clock()+timer:get_active_interval()
            state.cooldown_until=until_time
            state.next_offer_at=math.max(state.next_offer_at,until_time)
        end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            if color == Colors.GREY then
                local cooldown = text:match("^   You must wait (%d+) seconds before selling another vest%.$")
                if cooldown then
                    return { cooldown }
                end
            end
            return false
        end,
        function(cooldown)
            local seconds=tonumber(cooldown)+2
            _auto_vest_state.attempt=nil
            _get_active_timer():set_temp_interval(seconds)
            _auto_vest_state.cooldown_until=math.max(_auto_vest_state.cooldown_until,os.clock()+seconds)
            _auto_vest_state.next_offer_at=math.max(_auto_vest_state.next_offer_at,os.clock()+seconds)
        end
    )

    shared.event_handler:register(
        "PED_TICK",
        function(x, y, z)
            return _config.is_enabled[0] and not _auto_vest_state.aim_request and _get_active_timer():is_ready()
        end,
        _handle_ped_tick
    )
end

local announced=false
local function announce_mode()
    announced=true
    local mode=_config.vester_mode[0]
    if mode==VESTER_MODE.AUTOMATIC then
        local header='[Leone Menu] {FFFFFF}Vester Mode: Alliance'
        local line=header
        for _,gang in ipairs(Updates.get_alliance_roster()) do
            local name=('{%06X}%s'):format(gang.color,gang.short)
            local separator=line==header and ' - ' or ', '
            if #line + #separator + #name > 144 then
                sampAddChatMessage(line,0xFF1E3348)
                line=header..' - '..name
            else
                line=line..separator..name
            end
        end
        sampAddChatMessage(line,0xFF1E3348)
    else
        msg('Vester Mode: '..(mode==VESTER_MODE.URL and 'URL' or mode==VESTER_MODE.EVENTS and 'Events' or 'Manual'))
    end
end

Updates.on_roster_update=function()
    if announced and _config.vester_mode[0]==VESTER_MODE.AUTOMATIC and sampGetGamestate()==3 then announce_mode() end
end

local function _register_commands()
    sampRegisterChatCommand(
        "avest",
        function()
            _config.is_enabled[0] = not _config.is_enabled[0]
            msg(string.format("Auto Vest has been %s{FFFFFF}.",
                _config.is_enabled[0] and "{00FF00}enabled" or "{FF0000}disabled"))
            announce_mode()
        end
    )

    local function swap_mode()
        local mode=_config.command_mode.current[0]==COMMAND_MODE.DD and COMMAND_MODE.NORMAL or COMMAND_MODE.DD
        _config.command_mode.current[0]=mode
        local name,command=mode==COMMAND_MODE.DD and 'DD' or 'Normal',mode==COMMAND_MODE.DD and '/guardnear' or '/guard'
        msg(('Auto Vest Mode has changed to {00FF00}%s{FFFFFF} (%s) %ds delay'):format(name,command,_config.command_mode.intervals[mode][0]))
    end
    sampRegisterChatCommand('avmode',swap_mode)
    sampRegisterChatCommand('ddmode',swap_mode)
end

local AutoVest = {announce_mode=announce_mode}

function AutoVest:get_pending_offer() return _auto_vest_state.pending end

function AutoVest:get_timer()
    return _get_active_timer()
end

function AutoVest:get_cooldown_remaining()
    return math.max(0,math.ceil(_auto_vest_state.cooldown_until-os.clock()))
end

function AutoVest:get_last_recipient()
    return _auto_vest_state.last_vest_recipient_name
end

function AutoVest:register()
    carboneum.load(CONFIG_PATH, _config)
    skin_feed:set_url(_config.skin_url)
    if _config.command_mode.intervals[COMMAND_MODE.DD][0]==10 then _config.command_mode.intervals[COMMAND_MODE.DD][0]=7 end
    VestRules.register()

    _register_event_handlers()
    _register_commands()
    shared.event_handler:register('HOSPITAL_ADMITTED',function()return true end,function()
        _auto_vest_state.pending=nil;_auto_vest_state.attempt=nil;_auto_vest_state.aim_request=nil
        _auto_vest_state.cooldown_until=0
    end)
    shared.hotkey_manager:register('aim_vest',_config.aim.keys,function()
        local ok,ped=getCharPlayerIsTargeting(PLAYER_HANDLE)
        if not ok or not doesCharExist(ped) then return end
        local connected,id=sampGetPlayerIdByCharHandle(ped)
        if connected then _auto_vest_state.aim_request={id=id,name=sampGetPlayerNickname(id)} end
    end)
    shared.event_handler:register('PED_TICK',function()return _auto_vest_state.aim_request~=nil end,_process_aim_request)
    shared.event_handler:register('PED_TICK',function()
        return _ui_state.save_url_at or skin_feed.request or (_config.vester_mode[0]==VESTER_MODE.URL and skin_feed.url~='')
    end,function()
        skin_feed:tick(_config.vester_mode[0]==VESTER_MODE.URL)
        if _ui_state.save_url_at and os.clock()>=_ui_state.save_url_at then
            _ui_state.save_url_at=nil
            if not self:save_config() then _ui_state.save_url_at=os.clock()+5 end
        end
    end)
    shared.event_handler:register('SERVER_MESSAGE',function(_,text)
        local offer=_auto_vest_state.pending
        if not offer then return false end
        local plain=Rules.strip(text)
        local name=plain:match('^%* (.-) accepted your protection%.$')
            or plain:match('^%* (.-) accepted your protection, and the %$[%d,]+ was added to your money%.$')
        return name and name:gsub('_',' '):lower()==offer.name:gsub('_',' '):lower()
    end,function()
        _auto_vest_state.pending=nil
        _auto_vest_state.cooldown_until=0
    end)

    MainWindow:add_page("auto_vest", {
        icon = fa("VEST"),
        title = "Auto Vest",
        icon_box_color = imgui.ImVec4(0.5, 0.3, 0.7, 1),
        render_function = function()
            if AutoVest.render_ui_settings then
                AutoVest:render_ui_settings()
            end
        end
    })
end

function AutoVest:get_config()
    return _config
end

function AutoVest:get_overlay_config()
    return _config.overlay
end

function AutoVest:save_config()
    return carboneum.save(CONFIG_PATH, _config)
end

local vest_mode_tips={
    'This will vest the alliance skins added by Garries/Garry manually. If outdated, speak to him.',
    'This allows you to edit the skins yourself. It unlocks a cogwheel that allows you to fully customize the skins you want it to vest.',
    'This is mainly for events, it allows you to vest specific users or specific skins. I.E team deathmatch or events where you team up',
    "If you're technical enough to know what an HTML URL is, you can add your HTML skins list here and it will choose those skin IDs.",
}

function AutoVest:render_ui_settings()
    imgui.DrawChild('Auto Vest',function(width)
        H.toggle('Automatically vest nearby players - /avest','auto_vest',_config.is_enabled,width)
        imgui.Separator()
        H.bind('Aim and vest','aim_vest',_config.aim,width)
        imgui.Separator()
        imgui.Text('Command mode - /avmode or /ddmode to swap between Normal and DD')
        imgui.SameLine(width-250)
        imgui.SegmentedControl('command_mode',{'Normal','DD'},_config.command_mode.current,imgui.ImVec2(250,0))
        imgui.Separator()
        local mode_width=math.min(420,width-44)
        local label='Alliance skins to be vested'
        imgui.Text(label)
        local stacked=width-mode_width-50<imgui.CalcTextSize(label).x
        local current=_config.vester_mode[0]
        if current==VESTER_MODE.MANUAL or current==VESTER_MODE.EVENTS then
            if not stacked then imgui.SameLine(width-mode_width-40) end
            if imgui.AnimButton(fa('GEAR')) then
                local is_event=current==VESTER_MODE.EVENTS
                local editor=is_event and EventEditor or Editor
                local key=is_event and 'event_targets' or 'groups'
                editor:show(_config[key],function(value)
                    local previous=_config[key]
                    _config[key]=value
                    if self:save_config() then return true end
                    _config[key]=previous
                    return false
                end)
            end
            imgui.SameLine(width-mode_width)
        elseif not stacked then imgui.SameLine(width-mode_width) end
        mode_selection[0]=mode_order[current] or 0
        imgui.SegmentedControl('alliance_mode',{'Automatic','Manual','Events','URL'},mode_selection,imgui.ImVec2(mode_width,0),vest_mode_tips)
        local selected=mode_order[mode_selection[0]]
        if selected~=current then _config.vester_mode[0]=selected;self:save_config() end
        if _config.vester_mode[0]==VESTER_MODE.URL then
            local url,changed=H.input('##vest_skin_url',_config.skin_url,'HTML url here...',imgui.GetContentRegionAvail().x,2048)
            if changed then
                _config.skin_url=url
                skin_feed:set_url(url)
                _ui_state.save_url_at=os.clock()+0.5
            end
            if skin_feed.status then imgui.TextDisabled('%s',skin_feed.status) end
        end
        imgui.Separator()
        imgui.Text('Vest interval (seconds)');imgui.SameLine(width-120);imgui.SetNextItemWidth(120)
        imgui.InputInt('##vest_interval',_config.command_mode.intervals[_config.command_mode.current[0]])
        local interval=_config.command_mode.intervals[_config.command_mode.current[0]];interval[0]=math.max(1,interval[0])
        imgui.Separator()
        imgui.Text('Offer if vest is below');imgui.SameLine(width-120);imgui.SetNextItemWidth(120)
        imgui.InputInt('##offer_below',_config.offer_if_armor_below);_config.offer_if_armor_below[0]=math.max(0,math.min(100,_config.offer_if_armor_below[0]))
        imgui.Separator()
        H.toggle('Show offered-to overlay','offered_to',_config.overlay.display,width)
    end)
    require('src.components.AcceptVest'):render_ui_settings()
    H.position({_config.overlay,require('src.components.AcceptVest'):get_overlay_config()},'vesting')
    Editor:render()
    EventEditor:render()
end
return AutoVest

end

package.preload['src.components.Backup'] = function()
-- Module: F:\2025\EDrive\dev\luapack\src\components\Backup.lua

local bit = require("bit")
local carboneum = require("src.core.Config")
local fa = require("fAwesome7")
local imgui = require("upmimgui")

local MainWindow = require("src.ui.MainWindow")
local Overlay = require("src.ui.Overlay")

local CONFIG_PATH = "config/Leone Menu/backup.json"

local default_data = {
    overlay = Overlay.setup_overlay_defaults(
        false,
        0.943,
        0.487,
        12,
        8,
        5,
        4,
        true,
        { 0, 0, 0, 0.588 },
        true,
        { 0, 0, 0, 0.588 }
    ),
}

default_data.wanted=imgui.new.bool(false)
default_data.bind={keys={}}
local H=require('src.ui.Helpers')
local shared=require('src.shared')
local locations=require('src.core.CustomLocations')
local Rules=require('src.core.Rules')
local show_locations=false
local backup_active=false
local server_wanted_level
local interior_labels,labels_scanned={},false
local interior_game_text_until=0
local function observe_label(id,text)
    interior_labels[id]=type(text)=='string' and Rules.trim(Rules.strip(text)):upper()=='INTERIOR' or nil
end
local function interior_label_visible()
    local can_read=sampTextdrawIsExists and sampTextdrawGetString
    if not labels_scanned then
        labels_scanned=true
        -- A script reload can occur after the server has already shown the label.
        if can_read then
            for id=0,2047 do if sampTextdrawIsExists(id) then observe_label(id,sampTextdrawGetString(id)) end end
        end
    end
    for id in pairs(interior_labels)do
        if can_read then
            if sampTextdrawIsExists(id) then observe_label(id,sampTextdrawGetString(id)) else interior_labels[id]=nil end
        end
        if interior_labels[id] then return true end
    end
    return os.clock()<interior_game_text_until
end

local _config = default_data

local Backup = {}

local function wanted_level(value)
    if type(value)=='number' and value>=0 and value<=6 and value%1==0 then return value end
end

local function current_wanted_level()
    if server_wanted_level~=nil then return server_wanted_level end
    -- A reload may occur after the last wanted-level update from SA-MP.
    local first, level=storeWantedLevel(PLAYER_HANDLE)
    return wanted_level(level) or wanted_level(first)
end

function Backup:is_requesting(player_id)
    if not sampIsPlayerConnected(player_id) then
        return false
    end

    local color = sampGetPlayerColor(player_id)
    local alpha = bit.rshift(color, 24)

    return alpha == 0xAA
end

function Backup:register()
    carboneum.load(CONFIG_PATH, _config)
    shared.event_handler:register('SERVER_CONNECTED',function()return true end,function()
        backup_active=false
        server_wanted_level=nil
    end)
    shared.event_handler:register('SET_PLAYER_WANTED_LEVEL',function()return true end,function(level)
        server_wanted_level=wanted_level(level)
    end)
    shared.event_handler:register('SHOW_TEXTDRAW',function()return true end,function(id,data)observe_label(id,data.text)end)
    shared.event_handler:register('TEXTDRAW_SET_STRING',function()return true end,observe_label)
    shared.event_handler:register('HIDE_TEXTDRAW',function()return true end,function(id)interior_labels[id]=nil end)
    shared.event_handler:register('DISPLAY_GAME_TEXT',function()return true end,function(_,time,text)
        interior_game_text_until=Rules.trim(Rules.strip(text)):upper()=='INTERIOR' and os.clock()+time/1000 or 0
    end)

    shared.hotkey_manager:register('faction_backup',_config.bind.keys,function()
        local radio_only=interior_label_visible()
        if backup_active and not radio_only then
            sampSendChat('/nobackup');backup_active=false;return
        end
        local x,y,z=getCharCoordinates(PLAYER_PED)
        local interior=getActiveInterior()
        local special=locations.find(x,y,z,interior)
        local place
        if interior==0 then
            local zone=require('src.utils.ZoneManager'):get_zone(x,y)
            place=special and (special.name..', '..zone) or zone
        else
            place=special and special.name or 'Interior'
        end
        local wanted, ending = "", ""
        if _config.wanted[0] then
            local stars = current_wanted_level()
            if stars and stars>0 then
                wanted = ("Wanted with %d %s! "):format(stars, stars == 1 and "charge" or "charges")
                ending = "!"
            end
        end
        sampSendChat("/pr I need urgent backup, " .. wanted .. "Currently at " .. place .. ending)
        if not radio_only then sampSendChat('/fbackup');backup_active=true end
    end)
    MainWindow:add_page("backup", {
        icon = fa("BULLHORN"),
        title = "Backup",
        icon_box_color = imgui.ImVec4(0.95, 0.5, 0.2, 1),
        prepare_search = function() show_locations=false end,
        render_function = Backup.render_ui_settings
    })
end

function Backup:get_config()
    return _config
end

function Backup:get_overlay_config()
    return _config.overlay
end

function Backup:save_config()
    return carboneum.save(CONFIG_PATH, _config)
end

function Backup:render_ui_settings()
    if show_locations then
        imgui.Heading('All custom locations')
        imgui.BeginChild('backup_locations',imgui.ImVec2(0,-45),true)
        for _,b in ipairs(locations) do
            imgui.Text(b.name)
            if locations.has_interior(b.name) then imgui.Text(b.name..' Interior') end
            imgui.Separator()
        end
        imgui.EndChild()
        if imgui.AnimButton('Back') then show_locations=false end
        return
    end
    imgui.DrawChild("Backup", function(width)

        imgui.Text("Show active backup requests")
        imgui.SameLine(width - imgui.ToggleButtonWidth())
        imgui.ToggleButton('##show_active_backups',_config.overlay.display)
        imgui.Separator()
        imgui.Text('Gang backup keybind')
        imgui.SameLine(width-350)
        if imgui.AnimButton('All custom locations') then show_locations=true end
        imgui.SameLine(width-180)
        local keys=shared.hotkey_manager:draw_key_editor('faction_backup',imgui.ImVec2(180,0))
        if keys then _config.bind.keys=keys end
        imgui.Separator()
        H.toggle('Mention wanted level','backup_wanted',_config.wanted,width)
    end)

    imgui.Dummy(imgui.ImVec2(0, 5))
    require("src.components.Misc"):render_portable_radio()

    if _config.overlay.display[0] then
        Overlay.render_overlay_settings(_config.overlay, "backup")
    end
end

return Backup

end

package.preload['src.components.Capture'] = function()
local imgui=require('upmimgui')
local fa=require('fAwesome7')
local H=require('src.ui.Helpers')
local shared=require('src.shared')
local R=require('src.core.Rules')
local locations=require('src.core.CustomLocations')
local Points=require('src.components.Points')
local C={}
local attendance={name='',flagged=false,next=0}
local last_end={}
local function key(name) return R.trim(name:lower():gsub('^the ','')) end
local warning='!!!!!!POINT IS OVER STOP SHOOTING!!!!!!'

local function check_attendance(name,x,y,z,interior)
    if attendance.name~=name then attendance={name=name,flagged=false} end
    if attendance.flagged then return end
    attendance.interior=interior
    attendance.next=os.clock()+1
    attendance.flagged=locations.find(x,y,z,interior,true)~=nil
end
local function ended(name)
    local k=key(name);local now=os.clock()
    if last_end[k] and now-last_end[k]<5 then return end
    last_end[k]=now
    local point=Points:get_active_point()
    if not point.refresh_timer:is_paused() and key(point.name)==k and doesCharExist(PLAYER_PED) then
        -- A player already inside at the end counts even between samples.
        local x,y,z=getCharCoordinates(PLAYER_PED)
        check_attendance(k,x,y,z,getActiveInterior())
    end
    local flagged=attendance.flagged and attendance.name==k
    if attendance.name==k then attendance={name='',flagged=false} end
    -- Requested for every point end, including players who never attended.
    for i=1,5 do sampAddChatMessage('{FF0000}'..warning,0xFFFF0000) end
    if flagged and not isCharInAnyCar(PLAYER_PED) then
        require('src.ui.Dialogs').show('Leone Menu - Point ended','\n\t{FF0000}'..warning..'\n',0,'OK',nil,true,function() return not isCharInAnyCar(PLAYER_PED) end,'point_ended',true)
    end
end
function C:register()
    require('src.components.Regroup'):register()
    require('src.ui.MainWindow'):add_page('capture',{title='Turfs & Points',icon=fa('MAP'),render_function=function()
        require('src.components.Turfs'):render_ui_settings()
        require('src.components.Points'):render_ui_settings()
        imgui.DrawChild('Regroup checker',function()
            imgui.TextWrapped('Checks the surrounding area for our own members and displays who is not there when compared to /members list')
            imgui.Text('Quick usage: /rgcheck')
            if imgui.AnimButton('RGCHECK')then require('src.components.Regroup'):run()end
        end)
        H.position({require('src.components.Turfs'):get_overlay_config(),Points:get_overlay_config()},'capture')
    end})
    shared.event_handler:register('POINT_ENDED',function(name) return {name} end,ended)
    shared.event_handler:register('LOCAL_DAMAGE',function(player,damage)
        return player>=0 and player<65535 and damage>0
    end,function() require('src.ui.Dialogs').cancel('point_ended') end)
    shared.event_handler:register('SERVER_MESSAGE',function(color,text)
        local name=R.strip(text):match('^.- has taken control of the (.-) for .-%.$')
        return name and {name} or false
    end,ended)
    shared.event_handler:register('PED_TICK',function(x,y,z)
        local point=Points:get_active_point()
        if point.name=='' or point.refresh_timer:is_paused() then return false end
        local interior=getActiveInterior()
        local name=key(point.name)
        if attendance.name==name and (attendance.flagged
            or (interior==0 and attendance.interior==0 and os.clock()<attendance.next)) then return false end
        return {name,x,y,z,interior}
    end,check_attendance)
end
return C

end

package.preload['src.components.ChatDedup'] = function()
local R=require('src.core.Rules')
local D={}
local LAST_CHAT_ROW=99
local CHAT_REDRAW=0x63DA
-- PE entry points and CChat references for SA-MP 0.3.7 R1, R3-1 and R5-1.
local chat_refs={[0x31DF13]=0x21A0E4,[0xCC4D0]=0x26E8C8,[0xCBC90]=0x26EB80}
local enabled,last

function D.configure(setting)
    enabled=setting
    last=nil
end

local function chat_address()
    if not (sampGetBase and sampGetChatInfoPtr and readMemory and writeMemory) then return end
    local base,chat=sampGetBase(),sampGetChatInfoPtr()
    if not base or base==0 or not chat or chat==0 or readMemory(base,2,false)~=0x5A4D then return end
    local header=readMemory(base+0x3C,4,false)
    if not header or header<0x40 or header>0x1000 or readMemory(base+header,4,false)~=0x4550 then return end
    local ref=chat_refs[readMemory(base+header+0x28,4,false)]
    if ref and readMemory(base+ref,4,false)==chat then return chat end
end

local function replace_last(previous,updated)
    if #updated>143 or not (sampGetChatString and sampSetChatString) then return false end
    local chat=chat_address()
    if not chat then return false end
    local text,prefix,color,prefix_color=sampGetChatString(LAST_CHAT_ROW)
    if text~=previous.rendered or type(prefix)~='string' then return false end
    local name=R.trim(R.strip(prefix)):gsub(':$','')
    if name~=previous.prefix then return false end
    sampSetChatString(LAST_CHAT_ROW,updated,prefix,color,prefix_color)
    writeMemory(chat+CHAT_REDRAW,4,1,false)
    return true
end

local function combine(source,sender,raw,visible,prefix)
    if not enabled or not enabled[0] then last=nil;return end
    if last and last.source==source and last.sender==sender and last.prefix==prefix and last.raw==raw and last.visible==visible then
        local count=last.count+1
        local updated=('%s [x%d]'):format(visible,count)
        local ok,replaced=pcall(replace_last,last,updated)
        if ok and replaced then
            last.count=count
            last.rendered=updated
            return false
        end
    end
    last={source=source,sender=sender,raw=raw,visible=visible,rendered=visible,prefix=prefix,count=1}
end

function D.server(color,text,result)
    if result==false then return false end
    local visible=type(result)=='table' and result[2] or text
    if combine('server',color,text,visible,'')==false then return false end
    return result
end

function D.player(id,text)
    if not enabled or not enabled[0] then last=nil;return end
    if not sampIsPlayerConnected(id) then last=nil;return end
    return combine('player',id,text,text,sampGetPlayerNickname(id))
end

return D

end

package.preload['src.components.ClubFountains'] = function()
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

end

package.preload['src.components.Equipment'] = function()
-- Blackmarket loadouts use Sputnik's event/hotkey systems and server dialog responses.
local imgui=require('upmimgui')
local fa=require('fAwesome7')
local Config=require('src.core.Config')
local H=require('src.ui.Helpers')
local Rules=require('src.core.Rules')
local shared=require('src.shared')
local D=require('src.ui.Dialogs')
local MainWindow=require('src.ui.MainWindow')
local E={}
local MIN_PURCHASE_GAP=250
local cfg={enabled=imgui.new.bool(true),mute_fountains=imgui.new.bool(true),keys={},mode=imgui.new.int(1),delay=imgui.new.int(MIN_PURCHASE_GAP),delay_revision=0}
local file='config/Leone Menu/blackmarket.json'
local names={'Deagle + HP & Vest','Deagle + Sniper + HP & Vest','Deagle + Spas12 + HP & Vest','Deagle + Sniper + Spas12 + HP & Vest'}
local loadouts={{24},{24,34},{24,27},{24,27,34}}
local slots={[24]=2,[27]=3,[34]=6}
local singles={[24]={name='Deagle',guns={24}},[27]={name='SPAS-12',guns={27}},[34]={name='Sniper Rifle',guns={34}}}
local deagle_spas={name='Deagle & SPAS-12',guns={24,27}}
local deagle_sniper={name='Deagle & Sniper',guns={24,34}}
local restore={name='Full health and armor',guns={},restore=true}
local function owns(weapon)
    return getCharWeaponInSlot(PLAYER_PED,slots[weapon]+1)==weapon
end
local function full_health_and_armor()
    local health=getCharHealth(PLAYER_PED)
    if health>=5000000 then health=health-5000000 end
    return health>=100 and getCharArmour(PLAYER_PED)>=100
end
local function next_purchase(sequence)
    local loadout=loadouts[sequence.mode]
    local missing={}
    for _,weapon in ipairs(loadout)do
        if not sequence.bought[weapon] and not owns(weapon)then missing[weapon]=true end
    end
    -- A bundle is valid only when every gun in it is missing right now.
    if missing[24] and missing[27]then return deagle_spas end
    if missing[24] and missing[34]then return deagle_sniper end
    for _,weapon in ipairs(loadout)do if missing[weapon]then return singles[weapon]end end
    if not sequence.bought[restore] and not full_health_and_armor()then return restore end
end
local function fulfilled(purchase)
    for _,weapon in ipairs(purchase.guns)do if not owns(weapon)then return false end end
    return not purchase.restore or full_health_and_armor()
end
local RESPONSE_TIMEOUT=3
local pending
local function stop(reason)
    pending=nil
    if reason then msg(reason)end
end
local function request_dialog(sequence)
    sequence.phase='await_dialog';sequence.dialog_id=nil;sequence.deadline=os.clock()+RESPONSE_TIMEOUT
    samp_send_hidden_command('bm')
end
local function receipt_item(text)
    local plain=Rules.trim(Rules.strip(text)):lower()
    plain=plain:gsub('^[a-z ]+ donator:%s*','')
    local item=plain:match('^you have purchased (.-) for %$[%d,]+%.$')
    return item and (item:gsub('^an? ',''))
end
local function find_item(text,style,wanted)
    local index,line=0,0
    for row in (text..'\n'):gmatch('(.-)\n')do
        if style~=5 or line>0 then
            local plain=Rules.strip(row)
            -- Tabulated dialogs keep the item and price in separate columns.
            local name=Rules.trim((plain:match('^([^\t]*)') or plain):gsub('%$[%d,]+%s*$',''))
            if name:lower()==wanted:lower()then return index end
            index=index+1
        end
        line=line+1
    end
end
local function select_mode(mode)
    local name=names[mode]
    if not name then return msg('USAGE: /bms [1-4]') end
    cfg.mode[0]=mode
    E:save_config()
    local details=name:gsub('HP','Health'):gsub(' ([+&]) ',' {FFFFFF}%1 {33CCFF}')
    -- The default color supplies the prefix without another eight-byte tag.
    -- All four modes fit the SA-MP chat limit of 144 bytes with this label.
    sampAddChatMessage(('[Leone Menu] {FFFFFF}BMS {33CCFF}%d - %s'):format(mode,details),0xFF1E3348)
end
local function begin(mode)
    if pending then return msg('A blackmarket purchase is already running.') end
    local sequence={mode=mode,delay=cfg.delay[0],next_purchase_at=os.clock()+cfg.delay[0]/1000,bought={}}
    if not next_purchase(sequence)then return msg('This loadout is already complete, with full health and armor.')end
    pending=sequence
    request_dialog(sequence)
end
function E:register()
    Config.load(file,cfg)
    cfg.mode[0]=math.max(1,math.min(#names,cfg.mode[0]))
    cfg.delay[0]=math.max(MIN_PURCHASE_GAP,math.min(5000,cfg.delay[0]))
    if cfg.delay_revision==0 then
        if cfg.delay[0]==500 then cfg.delay[0]=MIN_PURCHASE_GAP end
        cfg.delay_revision=1
        E:save_config()
    end
    shared.hotkey_manager:register('blackmarket',cfg.keys,function() if cfg.enabled[0] then begin(cfg.mode[0]) end end)
    sampRegisterChatCommand('bms',function(args)
        args=Rules.trim(args)
        if args~='' then return select_mode(tonumber(args)) end
        D.show('Leone Menu - Blackmarket',table.concat(names,'\n'),2,'OK',function(index) if index>=0 then select_mode(index+1) end end)
    end)
    shared.event_handler:register('SEND_COMMAND',function(command)
        return pending and command:match('^/bm%s*$') and is_command_self_sent('bm')
    end,function() pending=nil end)
    shared.event_handler:register('SERVER_MESSAGE',function()
        return pending and pending.phase=='await_confirmation'
    end,function(_,text)
        if Rules.trim(Rules.strip(text))=="You don't have the cash for this item!" then
            stop()
        elseif receipt_item(text)==pending.purchase.name:lower() then
            pending.confirmed=true
        end
    end)
    shared.event_handler:register('SHOW_DIALOG',function(id,style,title,b1,b2,text)
        if pending then return {id,style,title,text}end
        return false
    end,function(id,style,title,text)
        local sequence=pending
        if Rules.trim(Rules.strip(title))~='Black Market' then
            stop('Another dialog opened; blackmarket purchase stopped.');return
        end
        if style~=2 and style~=4 and style~=5 then
            stop('Blackmarket did not return a purchasable list; purchase stopped.');return
        end
        -- A duplicate/reopened list must not queue the same purchase twice.
        if sequence.phase~='await_dialog' then return false end
        local wanted=next_purchase(sequence)
        if not wanted then pending=nil;sampSendDialogResponse(id,0,0,'');return false end
        if find_item(text,style,wanted.name)==nil then stop('Blackmarket list changed; purchase stopped.');return end
        sequence.phase='selecting';sequence.dialog_id=id
        sequence.deadline=math.max(os.clock(),sequence.next_purchase_at)+RESPONSE_TIMEOUT
        lua_thread.create(function()
            wait(math.max(0,(sequence.next_purchase_at-os.clock())*1000))
            if pending~=sequence or sequence.phase~='selecting' then return end
            -- Re-read just before buying: a gun/vest may have arrived during the wait.
            local purchase=next_purchase(sequence)
            if not purchase then pending=nil;sampSendDialogResponse(id,0,0,'');return end
            local found=find_item(text,style,purchase.name)
            if found==nil then stop('Blackmarket list changed; purchase stopped.');return end
            sequence.phase='await_confirmation';sequence.deadline=os.clock()+RESPONSE_TIMEOUT
            sequence.purchase=purchase
            sequence.confirmed=false
            sequence.next_purchase_at=os.clock()+sequence.delay/1000
            sequence.sending_response=true
            sampSendDialogResponse(id,1,found,'')
            sequence.sending_response=false
            while pending==sequence and not sequence.confirmed and not fulfilled(purchase)do
                if os.clock()>sequence.deadline then
                    stop('Blackmarket purchase was not confirmed; purchase stopped.');return
                end
                wait(50)
            end
            if pending~=sequence then return end
            -- A server receipt can arrive before the client updates its weapon slots.
            for _,weapon in ipairs(purchase.guns)do sequence.bought[weapon]=true end
            if purchase.restore then sequence.bought[restore]=true end
            if next_purchase(sequence) then request_dialog(sequence) else pending=nil end
        end)
        return false
    end)
    shared.event_handler:register('SEND_DIALOG_RESPONSE',function(id)
        return pending and id==pending.dialog_id and not pending.sending_response
    end,function()stop('Blackmarket purchase cancelled.')end)
    shared.event_handler:register('PED_TICK',function()return pending and os.clock()>pending.deadline end,
        function()stop(pending.phase=='await_confirmation' and 'Blackmarket purchase was not confirmed; purchase stopped.' or 'Blackmarket timed out; purchase stopped.')end)
    require('src.components.ClubFountains').register(shared.event_handler,cfg.mute_fountains)
    MainWindow:add_page('blackmarket',{title='Blackmarket',icon=fa('GUN'),render_function=function() E:render_ui_settings() end})
end
function E:save_config() return Config.save(file,cfg) end
function E:render_ui_settings()
    imgui.DrawChild('Blackmarket',function(width)
        imgui.Text('Select mode: /bms or /bms [Mode Number]')
        imgui.Separator()
        H.toggle('Keybind enabled','bm_enabled',cfg.enabled,width)
        imgui.Separator()
        H.bind('Keybind','blackmarket',cfg,width)
        imgui.Separator();imgui.Text('Keybind Modes:')
        for i,name in ipairs(names) do
            if cfg.mode[0]==i then imgui.TextColored(imgui.ImVec4(0,1,0,1),i..'. '..name) else imgui.Text(i..'. '..name) end
        end
        imgui.Separator();imgui.Text('Current Mode');imgui.SameLine(width-160);imgui.SetNextItemWidth(160);imgui.InputInt('##bm_mode',cfg.mode);cfg.mode[0]=math.max(1,math.min(4,cfg.mode[0]))
        imgui.Separator()
        imgui.Text('Purchase gap (ms)');imgui.SameLine(width-160);imgui.SetNextItemWidth(160);imgui.InputInt('##bm_delay',cfg.delay);cfg.delay[0]=math.max(MIN_PURCHASE_GAP,math.min(5000,cfg.delay[0]))
        imgui.Separator()
        H.toggle('Mute fountains in Maximus Club','bm_fountains',cfg.mute_fountains,width,
            'Silences the five fountain locations while you are inside Maximus Club. Other game sounds stay on.')
    end)
end
return E

end

package.preload['src.components.Extras'] = function()
-- Leone additions mounted in Sputnik's Miscellaneous page.
local imgui=require('upmimgui')
local Config=require('src.core.Config')
local H=require('src.ui.Helpers')
local R=require('src.core.Rules')
local shared=require('src.shared')
local Player=require('src.utils.Player')
local Overlay=require('src.ui.Overlay')
local Frequency=require('src.components.Frequency')
local Parachute=require('src.components.Parachute')
local ChatDedup=require('src.components.ChatDedup')
local E={}
local cfg={frisk={keys={}},repair={keys={}},skip=imgui.new.bool(true),anti_spam=imgui.new.bool(false),auto_freq=imgui.new.bool(false),last_frequency=0}
local file='config/Leone Menu/misc-extras.json'
local STARTUP_NOTICE_SECONDS=8
local state={para_until=0,last_notice=-10,notice_ready=false}
function E:register()
    Config.load(file,cfg)
    ChatDedup.configure(cfg.anti_spam)
    -- Legacy nonzero last_frequency was recorded only after a real radio reply.
    if cfg.frequency_known==nil then cfg.frequency_known=cfg.last_frequency~=0 end
    if cfg.frequency_initialized==nil then cfg.frequency_initialized=cfg.frequency_known or cfg.auto_freq[0] end
    Frequency:register(cfg,function()self:save_config()end)
    require('src.components.Vehicles'):register()
    shared.hotkey_manager:register('aim_frisk',cfg.frisk.keys,function()
        local aimed,ped=getCharPlayerIsTargeting(PLAYER_HANDLE)
        if not aimed or not doesCharExist(ped) then return end
        local connected,id=sampGetPlayerIdByCharHandle(ped)
        if connected then sampSendChat('/frisk '..id) end
    end)
    shared.hotkey_manager:register('repair_nearest',cfg.repair.keys,function()
        local ok,id=Player:get_closest_player_id(12,{function(id,ped) return isCharInAnyCar(ped) end})
        if ok then sampSendChat('/repair '..id..' 1') else msg('No nearby driver or passenger found.') end
    end)
    Parachute.new(cfg.skip,function()
        local now=os.clock()
        if now-state.last_notice>=10 then state.para_until=now+3;state.last_notice=now end
    end):register(shared.event_handler)
    sampRegisterChatCommand('skippara',function() cfg.skip[0]=not cfg.skip[0];msg('Skip parachute on scroll has been {1E3348}'..(cfg.skip[0] and 'enabled' or 'disabled')..'{FFFFFF}.') end)
    sampRegisterChatCommand('si',function(args) sampSendChat('/signcheck'..(args~='' and (' '..args) or '')) end)
    sampRegisterChatCommand('ins',function(args)
        local n=tonumber(args)
        if not n or n%1~=0 or n<1 or n>6 then
            msg('/ins [1-6]')
            sampAddChatMessage('1: All Saints Hospital - 2: County General Hospital - 3: Blueberry Clinic - 4: Maximus Club - 5: First House - 6: Second House',0xFFFFFFFF)
            return
        end
        sampSendChat('/insurance '..n)
    end)
    sampRegisterChatCommand('v',function() sampSendChat('/guardnear') end)
    local para=Overlay.setup_overlay_defaults(true,0.015,0.43,14,8,1,2,true,{0,0,0,0.75},true,{30/255,51/255,72/255,1})
    local loaded=Overlay.setup_overlay_defaults(true,0.015,0.50,17,10,1,6,true,{0.035,0.045,0.06,0.96},true,{30/255,51/255,72/255,1})
    Overlay.new(para,function() return os.clock()<state.para_until end,function(self) self:TextRGB('{FFFFFF}Parachute\navailable') end)
    Overlay.new(loaded,function()
        return state.notice_ready and (not state.loaded_until or os.clock()<state.loaded_until)
    end,function(self)
        state.loaded_until=state.loaded_until or os.clock()+STARTUP_NOTICE_SECONDS
        self:TextRGB('{FFFFFF}Leone Menu')
        imgui.PushFont(nil,13)
        imgui.Text('Version '..require('src.core.Updates').version)
        imgui.PopFont()
    end)
    addEventHandler('onScriptTerminate',function(scr)
        if scr==script.this then self:stop_startup_audio() end
    end)
end
local function startup_ready()
    return doesCharExist(PLAYER_PED) and sampIsLocalPlayerSpawned() and sampGetGamestate()==3
        and not sampIsDialogActive() and not isPauseMenuActive()
end
function E:can_update()
    return state.loaded_until~=nil and os.clock()>=state.loaded_until and startup_ready() and not sampIsChatInputActive()
end
function E:stop_startup_audio()
    local stream=state.audio
    state.audio=nil
    if stream then releaseAudioStream(stream) end
end
function E:loaded(on_ready)
    if shared.update_session then
        state.loaded_until=os.clock()
        Frequency:loaded()
        return
    end
    lua_thread.create(function()
        while not startup_ready() do wait(100) end
        wait(1000)
        while not startup_ready() do wait(100) end
        local ok,err=pcall(require('src.components.Fixes').preload_animations)
        if not ok then print('[Leone Menu] Animation preload failed: '..tostring(err)) end
        Frequency:loaded()
        state.notice_ready=true
        if on_ready then on_ready() end
        local ok,stream=pcall(loadAudioStream,getWorkingDirectory()..'/resource/Leone Menu/modloadedin.mp3')
        if ok and stream and stream~=0 then
            state.audio=stream
            setAudioStreamState(stream,1)
            wait(15000)
            self:stop_startup_audio()
        end
    end)
end
function E:get_config() return cfg end
function E:save_config() return Config.save(file,cfg) end
function E:render_frisk(width) H.bind('Aim and frisk a player','aim_frisk',cfg.frisk,width) end
function E:render_repair(width) H.bind('Offer $1 repair to nearest driver or passenger','repair_nearest',cfg.repair,width) end
function E:render_radio(width) H.toggle('Checks /fmotd for alliance frequency and changes freq','auto_freq',cfg.auto_freq,width,'Listens for /fmotd in chat to read the freq and auto swaps to the newest one, it does an automatic silent check every 5 minutes also') end
function E:render_random()
    imgui.DrawChild('Random',function(width)
        imgui.Text('Parachute')
        H.toggle('Skips over parachute but it reappears once you\'re falling - /skippara','skip_para',cfg.skip,width,"Skips over the parachute to the next available weapon or fist, displays a small overlay to notify you that you got a parachute. the parachute appears again when you're falling")
        imgui.Separator()
        if H.toggle('Anti Spam','anti_spam',cfg.anti_spam,width,
            'Prevent repeated messages by showing the count at the end of the chat.\ne.g. [x2] would mean the same chat was repeated 2 times in a row.') then
            ChatDedup.configure(cfg.anti_spam)
            self:save_config()
        end
        imgui.Separator()
        imgui.Text('Shortcuts');imgui.Text('Sign check - /si')
        imgui.Text('Change insurance location - /ins')
        imgui.Text('Guard nearby players quickly (guardnear) - /v')
        imgui.Text('Locate next or currently ongoing turf - /findturf')
        imgui.Text('Quickly reconnect to the server - /recon')
        imgui.Text('Quickly reconnect to the server with a different name - /name <name>')
        imgui.Text('Quickly drop the weapon you have in your hand currently - /dw')
    end)
end
function E:render_vehicles()
    imgui.DrawChild('Vehicles',function()
        imgui.Text('Spawn/Despawn vehicle:');imgui.Text('CMD: /vst [Slot Number]');imgui.Separator()
        imgui.Text('Find Vehicle:');imgui.Text('CMD: /fv [Slot Number]');imgui.Separator()
        imgui.Text('Tow vehicle (despawn, then spawn again):');imgui.Text('CMD: /vtow [Slot Number]')
    end)
end
return E

end

package.preload['src.components.Find'] = function()
-- Sputnik's periodic find system, without the removed Wanted/Badge/MDC features.
local imgui=require('upmimgui')
local fa=require('fAwesome7')
local Config=require('src.core.Config')
local MainWindow=require('src.ui.MainWindow')
local Player=require('src.utils.Player')
local Rules=require('src.core.Rules')
local shared=require('src.shared')
local Timer=require('src.core.Timer')
local H=require('src.ui.Helpers')
local cfg={interval=imgui.new.int(22),looking_after='',hide_redmarker=imgui.new.bool(true)}
local state={enabled=false,id=nil,command='find',has_sent=false}
local timer=Timer.new(cfg.interval)
local RECONNECT_INTERVAL=5
local F={}
local function announce()
    msg(string.format('AutoFind: {6DFB6D}ON{FFFFFF} -> %s (%d) | Level: {6DFB6D}%d{FFFFFF} | Ping: {6DFB6D}%d',cfg.looking_after:gsub('_',' '),state.id,sampGetPlayerScore(state.id),sampGetPlayerPing(state.id)))
end
local function stop(job_denied)
    state.enabled=false;state.next_lookup=nil;state.resume_at=nil
    if job_denied then
        sampAddChatMessage("[Leone Menu] {FFFFFF}Auto Find turned {FF0000}off{FFFFFF}, you're not a {00FF00}detective{FFFFFF}, go to {00FF00}LSPD HQ{FFFFFF} and get the job",0xFF1E3348)
    else
        msg('AutoFind: {FF0000}OFF')
    end
end
local function send_if_ready()
    if state.resume_at and os.clock()<state.resume_at then return end
    if state.has_sent and not timer:is_ready()then return end
    if Player:is_on_admin_duty()then return end
    timer:trigger();state.has_sent=true;sampSendChat('/'..state.command..' '..state.id)
end
local function wait_for_target(now)
    local text=('Waiting for %s to log back in.'):format(cfg.looking_after:gsub('_',' '))
    if printStringNow then printStringNow(text,2500)
    elseif not state.next_lookup then msg(text) end
    state.next_lookup=now+RECONNECT_INTERVAL
end

local function update_target()
    local now=os.clock()
    if not state.next_lookup and (not sampIsPlayerConnected(state.id)
        or sampGetPlayerNickname(state.id)~=cfg.looking_after) then
        wait_for_target(now)
    end
    if state.next_lookup then
        if now<state.next_lookup then return end
        local id=Player:get_player_id_by_name(cfg.looking_after)
        if not id then return wait_for_target(now) end
        local old_id=state.id
        state.id=id
        state.next_lookup=nil
        state.resume_at=now+RECONNECT_INTERVAL
        local name=cfg.looking_after:gsub('_',' ')
        if id~=old_id then
            msg(('AutoFind: {33CCFF}%s{FFFFFF} -> New ID: {6DFB6D}%d{FFFFFF} | Old ID: {FF0000}%d'):format(name,id,old_id))
        else
            msg(('AutoFind: %s logged back in (ID {6DFB6D}%d{FFFFFF}).'):format(name,id))
        end
    end
    send_if_ready()
end

local function run(command,args)
    args=args:match('^%s*(.-)%s*$')
    if args=='' and state.enabled and state.command==command then stop();return end
    local query=args~='' and args or cfg.looking_after
    if query=='' then return msg('USAGE: /af [Player ID / Name]') end
    local id=Player:resolve_player_id(query);if not id then return end
    local name=sampGetPlayerNickname(id)
    if state.enabled and state.command==command and name==cfg.looking_after then stop();return end
    state.id=id;state.command=command;state.enabled=true;cfg.looking_after=name
    state.next_lookup=nil;state.resume_at=nil
    send_if_ready();announce();Config.save('config/Leone Menu/autofind.json',cfg)
end
function F:register()
    Config.load('config/Leone Menu/autofind.json',cfg);cfg.interval[0]=math.max(15,math.min(140,cfg.interval[0]))
    sampRegisterChatCommand('af',function(args) run('find',args) end)
    sampRegisterChatCommand('afco',function(args) run('cohort',args) end)
    sampRegisterChatCommand('afcho',function(args) run('cohort',args) end)
    shared.event_handler:register('PED_TICK',function()
        return state.enabled and sampIsLocalPlayerSpawned()
    end,update_target)
    shared.event_handler:register('PLAYER_QUIT',function(id)
        return state.enabled and not state.next_lookup and id==state.id
    end,function() wait_for_target(os.clock()) end)
    shared.event_handler:register('PLAYER_JOIN',function(_,_,_,name)
        return state.enabled and state.next_lookup and name==cfg.looking_after
    end,function() state.next_lookup=0 end)
    shared.event_handler:register('SERVER_MESSAGE',function(_,text)
        return state.enabled and Rules.trim(Rules.strip(text))=='You are not a detective.'
    end,function() stop(true);return false end)
    shared.event_handler:register('SERVER_MESSAGE',function(color,text)
        return state.has_sent and (text=='You are unable to find this person.' or text=="You can't find that person as they're hidden in one of their turfs." or text=='You have already searched for someone - wait a little.')
    end,function() timer:set_temp_interval(math.max(state.has_sent and timer:time_remaining()or 0,5));state.has_sent=true end)
    shared.event_handler:register('SEND_COMMAND',function(command)
        local name=command:match('^/(%S+)')
        return name and (name:lower()=='find' or name:lower()=='cohort')
    end,function()timer:trigger();state.has_sent=true end)
    shared.event_handler:register('DISPLAY_GAME_TEXT',function(style,time,text)
        return cfg.hide_redmarker[0] and require('src.core.Rules').strip(text):lower():find('redmarker gone',1,true)~=nil
    end,function() return false end)
    MainWindow:add_page('find',{title='Autofind',icon=fa('LOCATION_DOT'),render_function=function() F:render_ui_settings() end})
end
function F:save_config() return Config.save('config/Leone Menu/autofind.json',cfg) end
function F:cooldown_remaining()
    return state.has_sent and math.ceil(timer:time_remaining()) or 0
end
function F:find_once(id)
    if self:cooldown_remaining()>0 or not sampIsPlayerConnected(id) then return false end
    timer:trigger();state.has_sent=true
    samp_send_hidden_command('find',tostring(id))
    return true
end
function F:render_ui_settings()
    imgui.DrawChild('Autofind',function(width)
        imgui.Text('Find Player:');imgui.Text('CMD: /af [Player ID / Name]');imgui.Separator()
        imgui.Text('Cohort Player:');imgui.Text('CMD: /afco [Player ID / Name]')
        imgui.TextWrapped('Note: It will find the player as well as their cohort.');imgui.Separator()
        imgui.Text('Adjust Cooldown (seconds):');imgui.Spacing()
        imgui.Text('Currently');imgui.SameLine();imgui.SetNextItemWidth(160);imgui.InputInt('##find_interval',cfg.interval);cfg.interval[0]=math.max(15,math.min(140,cfg.interval[0]))
        imgui.Separator();imgui.Text('Suggested Cooldown:')
        for i,v in ipairs({125,85,65,35,20}) do imgui.Text('Level '..i..': '..v..'s') end
        imgui.TextWrapped('Note: To prevent lag issues add an extra 4-5 seconds.')
    end)
    imgui.DrawChild('Display##autofind',function(width) H.toggle('Hide Redmarker Message','hide_redmarker',cfg.hide_redmarker,width) end)
end
return F

end

package.preload['src.components.Fixes'] = function()
-- Module: F:\2025\EDrive\dev\luapack\src\components\Fixes.lua

local ffi = require("ffi")
local memory = require("memory")
local vk = require("vkeys")
local shared = require("src.shared")

local function _apply_rendering_fixes()

    memory.write(0x6E1D4F, 2, 1, false)

    memory.write(0x6FB9A0, 0x1C, 1, false)

    memory.write(0x7069F5, 0xEB, 1, false)

    memory.fill(0x70A83B, 0x90, 6, false)

    memory.fill(0x70A4CB, 0x90, 6, false)

    memory.write(0x6E1425, 1, 1, false)

    memory.write(0x884984, 0, 4, false)
end

local function _apply_framerate_fixes()

    memory.write(0x53E94C, 0x00, 1, false)

    memory.write(0xC2B9CC, 0x3EB3B675, 4, false)

    memory.fill(0x524FD7, 0x90, 0x1B, false)

    memory.write(0x736F88, 0, 4, false)
end

local function _apply_general_fixes()

    memory.write(0x745BC9, 0x9090, 2, false)

    memory.write(0x7459E1, 0x9090, 2, false)

    memory.fill(0x6D6517, 0x90, 2, false)
    memory.fill(0x6D0E43, 0x90, 2, false)

    memory.write(0x63F576, 0xEB, 1, false)

    memory.fill(0x460773, 0x90, 7, false)

    memory.copy(0x4EB9A0, memory.strptr('\xC2\x04\x00'), 3, true)

    memory.write(sampGetBase() + 0x2D3C45, 0, 2, true)
end

local function _preload_animations()
    ffi.cdef [[
        typedef void (__cdecl *AddAnimBlockRef_t)(int index);
        unsigned long __stdcall GetEnvironmentVariableA(const char*,char*,unsigned long);
        int __stdcall SetEnvironmentVariableA(const char*,const char*);
    ]]
    -- Model references live for the GTA process, across Lua script reloads.
    local kernel=ffi.load('kernel32')
    local preload_marker='LEONE_MENU_ANIMATION_REFS'
    if kernel.GetEnvironmentVariableA(preload_marker,nil,0)>0 then return end

    local AddAnimBlockRef = ffi.cast("AddAnimBlockRef_t", 0x4D3FB0)
    local animBlocksIdStart = memory.read(0x48C36B + 2, 4, true)
    local ms_numAnimBlocks = memory.read(0xB4EA30, 4, true)

    for id = 1, ms_numAnimBlocks - 1 do
        local modelId = animBlocksIdStart + id
        requestModel(modelId)
        AddAnimBlockRef(id)
    end

    loadAllModelsNow()
    kernel.SetEnvironmentVariableA(preload_marker,'1')
end

local function _register_event_handlers()

    shared.event_handler:register(
        "PED_TICK_IN_CAR",
        function(x, y, z, vehicle_handle, is_driver)
            if is_driver then
                return { vehicle_handle }
            end
            return false
        end,
        function(vehicle_handle)

            if isKeyJustPressed(vk.VK_H) and not is_cursor_active() then
                switchCarSiren(vehicle_handle, not isCarSirenOn(vehicle_handle))
            end
        end
    )
end

local Fixes = {}

function Fixes:register()
    _apply_rendering_fixes()
    _apply_framerate_fixes()
    _apply_general_fixes()

    _register_event_handlers()
end

Fixes.preload_animations=_preload_animations

return Fixes

end

package.preload['src.components.Frequency'] = function()
-- One /stats read on the first manual enable, then compare MOTDs with the last confirmed radio frequency.
local R=require('src.core.Rules')
local shared=require('src.shared')
local F={}
local cfg,save
local s
local LOGIN_SCANS={{delay=3000,rows=15},{delay=6000,rows=20}}
local function reset_session()
    local first_read_pending=s and s.first_read_pending
    -- Only a radio confirmation or /stats writes this cache, never a request.
    s={enabled=cfg.auto_freq[0],first_read_pending=first_read_pending,
       current=cfg.frequency_known and tonumber(cfg.last_frequency) or nil,
       next_motd=os.clock()+300,motd_until=0,stats_until=0,stats_capture_until=0}
end
local function ready()
    return F.initialized and doesCharExist(PLAYER_PED) and sampIsLocalPlayerSpawned()
        and sampGetGamestate()==3 and not sampIsDialogActive() and not isPauseMenuActive()
end
local function remember(n)
    cfg.last_frequency=n;cfg.frequency_known=true;s.current=n
    save()
end
local function request_motd()
    s.motd_until=os.clock()+6;s.next_motd=os.clock()+300
    samp_send_hidden_command('fmotd')
end
local function observe_motd(freq,now)
    s.login_attempt=nil
    s.desired=freq;s.desired_at=now;s.need_apply=true
    if cfg.auto_freq[0] then s.next_motd=now+300 end
end

local function read_chat_rows(limit)
    local rows={}
    -- SA-MP stores the newest line at index 99, including when chat is sparse.
    for row=99,100-limit,-1 do
        local ok,text,prefix=pcall(sampGetChatString,row)
        if not ok then return end
        rows[#rows+1]={text=text or '',prefix=prefix or ''}
    end
    return rows
end

local function same_row(a,b)
    return a.text==b.text and a.prefix==b.prefix
end

local function find_login_motd(before,rows)
    -- Match the newest pre-login rows to the older end of this scan.
    -- The first overlap found is the longest and excludes the most old rows.
    local new_count
    for offset=0,#rows-1 do
        local i=1
        while offset+i<=#rows and same_row(before[i],rows[offset+i]) do i=i+1 end
        if offset+i>#rows then new_count=offset;break end
    end

    for i=1,new_count or #rows do
        local row=rows[i]
        local freq=row.prefix=='' and R.frequency(row.text)
        if freq then
            if new_count then return freq end
            -- Chat may have moved by more than the entire scan, or an old
            -- line may have changed. Reject a candidate also in the snapshot.
            local old=false
            for _,prior in ipairs(before) do
                if prior.prefix=='' and R.frequency(prior.text)==freq then old=true;break end
            end
            if not old then return freq end
        end
    end
end

local function start_login_scan(id)
    local before=read_chat_rows(LOGIN_SCANS[#LOGIN_SCANS].rows)
    if not before then return end
    local attempt={}
    s.login_attempt=attempt
    lua_thread.create(function()
        -- Both Enter and clicking Login send the dialog's affirmative response.
        while s.login_attempt==attempt and sampIsDialogActive() and sampGetCurrentDialogId()==id do
            wait(0)
        end
        for _,scan in ipairs(LOGIN_SCANS) do
            if s.login_attempt~=attempt or not cfg.auto_freq[0] then return end
            wait(scan.delay)
            if s.login_attempt~=attempt or not cfg.auto_freq[0] then return end
            local rows=read_chat_rows(scan.rows)
            if not rows then break end
            local freq=find_login_motd(before,rows)
            if freq then observe_motd(freq,os.clock());return end
        end
        if s.login_attempt==attempt then s.login_attempt=nil end
    end)
end
local function first_read()
    cfg.frequency_initialized=true;save()
    s.stats_until=os.clock()+6;s.stats_capture_until=s.stats_until;s.stats_header=false
    print('[Frequency] First manual enable: requesting /stats once.')
    samp_send_hidden_command('stats')
end
function F:loaded()
    self.initialized=true
    s.next_motd=os.clock()+300
end
function F:tick()
    local now=os.clock()
    local enabled=cfg.auto_freq[0]
    if enabled~=s.enabled then
        s.enabled=enabled
        if enabled then
            if not cfg.frequency_initialized then s.first_read_pending=true
            elseif not s.desired_at or now-s.desired_at>300 then s.next_motd=now end
            s.need_apply=true
        else
            s.first_read_pending=false;s.stats_until=0;s.stats_capture_until=0
            s.motd_until=0;s.pending=nil;s.need_apply=false
            s.login_attempt=nil
        end
    end
    if not enabled then return end
    if s.stats_until>0 and now>s.stats_until then
        s.stats_until=0;s.stats_capture_until=0
        -- Continue using a known/confirmed frequency and the MOTD, never /stats again.
        print('[Frequency] First-enable /stats reply was not received; waiting for alliance MOTD.')
        s.need_apply=true
        if not s.desired_at or now-s.desired_at>300 then s.next_motd=now end
    end
    if s.pending and now>s.set_until then s.pending=nil end
    if not ready() then return end
    if s.first_read_pending then s.first_read_pending=false;first_read();return end
    if s.stats_until>0 then return end
    if now>=s.next_motd then request_motd()end
    if s.need_apply and s.desired~=nil then
        s.need_apply=false
        if s.current~=s.desired and s.pending~=s.desired then
            s.pending=s.desired;s.set_until=now+8
            sampSendChat('/setfreq '..s.desired)
        end
    end
end
function F:register(settings,on_save)
    cfg=settings;save=on_save
    reset_session()
    self.initialized=false
    shared.event_handler:register('SERVER_CONNECTED',function()return true end,reset_session)
    shared.event_handler:register('SHOW_DIALOG',function(id,style,title,button)
        return (style==2 or style==3) and R.trim(R.strip(title)):lower()=='login' and R.trim(R.strip(button)):lower()=='login'
    end,function(id)
        s.login_dialog=id
        s.login_attempt=nil
    end)
    shared.event_handler:register('SEND_DIALOG_RESPONSE',function(id,button)
        if id==s.login_dialog then return {id,button} end
    end,function(id,button)
        s.login_dialog=nil
        if button==1 and cfg.auto_freq[0] and sampGetChatString then start_login_scan(id) end
    end)
    shared.event_handler:register('SERVER_MESSAGE',function(color,text)return {color,text}end,function(color,text)
        local plain=R.strip(text);local now=os.clock()
        local confirmed=tonumber(plain:match('^You have set the frequency of your portable radio to (%-?%d+) kHz%.$'))
        if confirmed then
            local automatic=s.pending==confirmed
            remember(confirmed)
            if automatic then s.pending=nil;msg('Freq has changed to {1E3348}'..confirmed);return false end
            return
        end
        local radio=plain:match('Radio:%s*(%-?%d+)')
        if cfg.auto_freq[0] and s.stats_until>0 and radio then
            remember(tonumber(radio));s.stats_until=0;s.need_apply=true
            if not s.desired_at or now-s.desired_at>300 then s.next_motd=now+0.5 end
            return false
        end
        if cfg.auto_freq[0] and (s.stats_capture_until or 0)>now and
            (plain:match('^_+$') or plain:find('(Level:',1,true) or plain:find('(Family:',1,true) or
             plain:find('(Total wealth:',1,true) or plain:find('(Respect points:',1,true) or
             plain:find('(Crimes:',1,true) or plain:find('(Rope:',1,true))then
            if plain:match('^_+$')then
                if s.stats_header then s.stats_capture_until=0 else s.stats_header=true end
            end
            return false
        end
        local freq=R.frequency(plain)
        if freq then
            observe_motd(freq,now)
            if cfg.auto_freq[0]then
                if now<s.motd_until then s.motd_until=0;return false end
            end
        end
    end)
    -- A manual /fmotd reply stays visible even if an automatic request is pending.
    shared.event_handler:register('SEND_COMMAND',function(command)
        return R.trim(command):lower()=='/fmotd' and is_command_self_sent('fmotd')
    end,function()s.motd_until=0 end)
    shared.event_handler:register('PED_TICK',function()return true end,function()self:tick()end)
end
return F

end

package.preload['src.components.FriskWarning'] = function()
local Player=require('src.utils.Player')
local Rules=require('src.core.Rules')
local events=require('src.shared').event_handler
local Frisk={}
local request,stream,playing

local function normalized(name) return Rules.trim(name):gsub('_',' '):lower() end

local function release()
    if stream then releaseAudioStream(stream);stream=nil end
    playing=false
end

function Frisk.play()
    if playing then return end
    playing=true
    lua_thread.create(function()
        local ok,handle=pcall(loadAudioStream,getWorkingDirectory()..'/resource/Leone Menu/Sniperwarning.mp3')
        if ok and handle and handle~=0 then
            stream=handle
            setAudioStreamState(stream,1)
            wait(4000)
        end
        release()
    end)
end

function Frisk.register(enabled)
    events:register('SEND_COMMAND',function(command)
        local target=command:match('^/frisk%s+(.+)$')
        return target and {target}
    end,function(target)
        local id=Player:resolve_player_id(target,true)
        request=id and {name=normalized(sampGetPlayerNickname(id)),expires=os.clock()+8}
    end)
    events:register('SERVER_MESSAGE',function(_,text)
        return enabled[0] and request and os.clock()<=request.expires and {Rules.trim(Rules.strip(text))}
    end,function(text)
        local header=text:match('^%*%*%*%s+(.-)\'s? weapons%.%.%.%s+%*%*%*$')
        if header then request.weapons=normalized(header)==request.name;return end
        if request.weapons and text=='Weapon: Sniper Rifle.' then request.sniper=true;return end
        local officer,target=text:match('^%* (.-) has frisked (.-)%.$')
        if not officer or normalized(target)~=request.name then return end
        local connected,my_id=sampGetPlayerIdByCharHandle(PLAYER_PED)
        if not connected or normalized(sampGetPlayerNickname(my_id))~=normalized(officer) then return end
        local sniper=request.sniper
        request=nil
        if sniper then Frisk.play() end
    end)
    addEventHandler('onScriptTerminate',function(scr)
        if scr==script.this then release() end
    end)
end

return Frisk

end

package.preload['src.components.Home'] = function()
local imgui=require('upmimgui')
local fa=require('fAwesome7')
local H=require('src.ui.Helpers')
local U=require('src.core.Updates')
local MainWindow=require('src.ui.MainWindow')
local Home={reload_requested=false,update_check_requested=false}
local alliance_colors={}
function Home:register()
    MainWindow:add_page('home',{title='Home',icon=fa('HOUSE'),order=0,render_function=function()
        imgui.Heading('Leone Menu')
        imgui.Text('Leone Menu V'..U.version)
        imgui.DrawChild('Credits',function()
            imgui.TextWrapped('Built on Sputnik, created by Kev and Futurestunt. Thank you for the original menu and its systems.')
            if imgui.AnimButton('Kev - forum profile') then H.open('https://forums.hzgaming.net/member.php/49614-Kev') end
            if imgui.AnimButton('Sputnik - original forum thread') then H.open('https://forums.hzgaming.net/showthread.php/639069-sputnik-the-non-shady-alternative-to-PEMENU') end
            imgui.Separator()
            imgui.Text('Leone Menu by Garry')
            if imgui.AnimButton('Garry - forum profile') then H.open('https://forums.hzgaming.net/member.php/25596-Garry') end
            if imgui.AnimButton('Discord: garries - click to copy') then setClipboardText('garries');msg('Discord username copied: {1E3348}garries{FFFFFF}.') end
        end)
        if imgui.AnimButton(fa('ROTATE')..' Reload Leone Menu') then Home.reload_requested=true end
        imgui.SameLine()
        if imgui.AnimButton('Check for updates') then Home.update_check_requested=true end
        imgui.TextWrapped(U.status)
        imgui.TextWrapped(U.skins_status)
        imgui.Text('Alliance Skin Date: '..(U.alliance.date or 'Unavailable'))
        if imgui.IsItemHovered() then imgui.SetTooltip('Day/Month/year - Swedish Timezone') end
        imgui.TextUnformatted('Alliance skins included:')
        for _,gang in ipairs(U.get_alliance_roster()) do
            local color=gang.color
            if not alliance_colors[color] then
                alliance_colors[color]=imgui.ImVec4(math.floor(color/65536)/255,math.floor(color/256)%256/255,color%256/255,1)
            end
            imgui.SameLine()
            if imgui.CalcTextSize(gang.short).x > imgui.GetContentRegionAvail().x then imgui.NewLine() end
            imgui.TextColored(alliance_colors[color],gang.short)
            if imgui.IsItemHovered() then imgui.SetTooltip('%s',gang.name) end
        end
    end})
    MainWindow:select_page('home')
end
return Home

end

package.preload['src.components.Keybinds'] = function()
-- Retains Sputnik's shared hotkey editor and execution manager.
local imgui=require('upmimgui')
local fa=require('fAwesome7')
local Config=require('src.core.Config')
local MainWindow=require('src.ui.MainWindow')
local shared=require('src.shared')
local H=require('src.ui.Helpers')
local K={}
local cfg={binds={},next_id=1}
local file='config/Leone Menu/keybinds.json'
local draft={entries={''},keys={}}
local entry_gap_ms=300
local function register(b)
    local running=false
    local function trigger()
        if not b.enabled[0] or running or #b.entries==0 then return end
        send_user_command(b.entries[1])
        if #b.entries==1 then return end

        running=true
        lua_thread.create(function()
            for i=2,#b.entries do
                wait(entry_gap_ms)
                if not b.enabled[0] or sampGetGamestate()~=3 or not sampIsLocalPlayerSpawned() then break end
                local ok,err=pcall(send_user_command,b.entries[i])
                if not ok then
                    print('[Leone Menu] Error in keybind: '..tostring(err))
                    break
                end
            end
            running=false
        end)
    end
    local name='custom_'..b.id
    if not shared.hotkey_manager:register(name,b.keys,trigger) then
        b.keys={}
        shared.hotkey_manager:register(name,b.keys,trigger)
    end
end
function K:register()
    Config.load(file,cfg)
    for _,b in ipairs(cfg.binds) do
        b.entries=b.entries or {b.command}
        b.command=nil
        local saved=b.enabled;b.enabled=imgui.new.bool(type(saved)=='table' and saved.__array and saved.__array[1]~=false or saved==true)
        b.keys=b.keys or {};register(b);cfg.next_id=math.max(cfg.next_id,b.id+1)
    end
    shared.hotkey_manager:register('custom_draft',{},function() end)
    MainWindow:add_page('keybinds',{title='Keybinds',icon=fa('KEYBOARD'),render_function=function() K:render_ui_settings() end})
end
function K:save_config() return Config.save(file,cfg) end

local function draw_entries()
    local entry_width=350
    local button_size=imgui.ImVec2(imgui.GetFrameHeight(),0)
    local hint='Add your text here...'
    draft.entries[1]=H.input('##custom_entry1',draft.entries[1],hint,entry_width,128)
    imgui.SameLine()
    if imgui.AnimButton('+##custom_entry_add',button_size) then
        draft.entries[#draft.entries+1]=''
        draft.scroll_to_end=true
    end
    if imgui.IsItemHovered() then imgui.SetTooltip('if your keybinds requires more than 1 thing, press here') end

    if #draft.entries==1 then return end
    local style=imgui.GetStyle()
    local width=entry_width+style.ItemSpacing.x+button_size.x+style.ScrollbarSize
    local height=math.min(#draft.entries-1,6)*imgui.GetFrameHeightWithSpacing()
    if imgui.BeginChild('custom_extra_entries',imgui.ImVec2(width,height),false) then
        local remove
        for i=2,#draft.entries do
            draft.entries[i]=H.input('##custom_entry'..i,draft.entries[i],hint,entry_width,128)
            imgui.SameLine()
            if imgui.AnimButton('-##custom_entry_remove'..i,button_size) then remove=i end
        end
        if remove then table.remove(draft.entries,remove) end
        if draft.scroll_to_end then imgui.SetScrollHereY(1);draft.scroll_to_end=false end
    end
    imgui.EndChild()
end

local function draw_saved_binds()
    local style=imgui.GetStyle()
    local height=imgui.GetFrameHeight()
    local key_width=155
    local controls_width=imgui.ToggleButtonWidth()+key_width+height+2*style.ItemSpacing.x
    imgui.PushStyleVar(imgui.StyleVar.CellPadding,imgui.ImVec2(10,8))
    if not imgui.BeginTable('##saved_keybinds',2,imgui.TableFlags.RowBg+imgui.TableFlags.BordersInnerH) then
        imgui.PopStyleVar()
        return
    end
    imgui.TableSetupColumn('Entries',imgui.TableColumnFlags.WidthStretch)
    imgui.TableSetupColumn('Controls',imgui.TableColumnFlags.WidthFixed,controls_width)
    local remove
    for i,b in ipairs(cfg.binds) do
        imgui.PushID(b.id)
        imgui.TableNextRow(0,height+16)
        if imgui.TableNextColumn() then
            local start_x=imgui.GetCursorPosX()
            local wrap_x=start_x+imgui.GetContentRegionAvail().x
            local number_width=imgui.CalcTextSize(tostring(#b.entries)..'.').x+style.ItemSpacing.x
            imgui.SetCursorPosY(imgui.GetCursorPosY()+(height-imgui.GetTextLineHeight())/2)
            imgui.PushTextWrapPos(wrap_x)
            for index,entry in ipairs(b.entries) do
                if #b.entries>1 then
                    imgui.TextDisabled(tostring(index)..'.')
                    imgui.SameLine(start_x+number_width)
                end
                imgui.TextUnformatted(entry)
            end
            imgui.PopTextWrapPos()
        end
        if imgui.TableNextColumn() then
            imgui.ToggleButton('##enabled',b.enabled)
            imgui.SameLine()
            local keys=shared.hotkey_manager:draw_key_editor('custom_'..b.id,imgui.ImVec2(key_width,0))
            if keys then b.keys=keys end
            imgui.SameLine()
            if imgui.AnimButton(fa('TRASH'),imgui.ImVec2(height,0)) then remove=i end
        end
        imgui.PopID()
    end
    imgui.EndTable()
    imgui.PopStyleVar()
    if remove then
        local b=table.remove(cfg.binds,remove)
        b.enabled[0]=false
        shared.hotkey_manager:unregister('custom_'..b.id)
        K:save_config()
    end
end

function K:render_ui_settings()
    imgui.Text('Keybinds:')
    local area=imgui.GetContentRegionAvail()
    if imgui.BeginChild('custom_binds',imgui.ImVec2(0,math.max(120,area.y-48)),true) then draw_saved_binds() end
    imgui.EndChild()
    if imgui.AnimButton('Add') then draft={entries={''},keys={}};shared.hotkey_manager.registered.custom_draft.keys={};imgui.OpenPopup('Add Keybind') end
    if imgui.BeginPopupModal('Add Keybind',nil,imgui.WindowFlags.AlwaysAutoResize) then
        draw_entries()
        local keys=shared.hotkey_manager:draw_key_editor('custom_draft',imgui.ImVec2(180,0));if keys then draft.keys=keys end
        if imgui.AnimButton('Save') then
            local entries,valid={},true
            for _,entry in ipairs(draft.entries) do
                if entry:find('[\r\n]') then valid=false;break end
                if entry:find('%S') then entries[#entries+1]=entry end
            end
            if not valid or #entries==0 or #draft.keys==0 then msg('Enter text or a command and choose a keybind.')
            else
                shared.hotkey_manager.registered.custom_draft.keys={}
                local b={id=cfg.next_id,entries=entries,keys=draft.keys,enabled=imgui.new.bool(true)}
                cfg.next_id=cfg.next_id+1;cfg.binds[#cfg.binds+1]=b;register(b);self:save_config();imgui.CloseCurrentPopup()
            end
        end
        imgui.SameLine();if imgui.AnimButton('Cancel') then shared.hotkey_manager.registered.custom_draft.keys={};imgui.CloseCurrentPopup() end
        imgui.EndPopup()
    end
end
return K

end

package.preload['src.components.Lawyer'] = function()
local bit=require('bit')
local fa=require('fAwesome7')
local imgui=require('upmimgui')
local Colors=require('src.core.Colors')
local Config=require('src.core.Config')
local H=require('src.ui.Helpers')
local MainWindow=require('src.ui.MainWindow')
local Overlay=require('src.ui.Overlay')
local Player=require('src.utils.Player')
local Realign=require('src.utils.ElementRealigner')
local Rules=require('src.core.Rules')
local shared=require('src.shared')

local Lawyer={}
local path='config/Leone Menu/lawyer.json'
local cfg={cooldown=imgui.new.int(70),defend={keys={}},free={keys={}},overlay=Overlay.setup_overlay_defaults(
    true,0.015,0.64,14,6,1,2,true,{0,0,0,0.588},true,{0,0,0,0.588})}
local labels={defend='Auto Lawyer',free='Auto Free'}
local commands={defend='al',free='afree'}
local last_targets,active={},{}
local pending,wanted,last_mode
local wanted_cache,next_wanted_at,manual_wanted_until=nil,0,0
local WANTED_REPLY_SECONDS=4
local cooldown_until=0
local attempted_until=0

local function plain_name(name) return Rules.trim(name):gsub('_',' ') end
local function notify(text) sampAddChatMessage('[Leone Mods] {FFFFFF}'..text,0xFF1E3348) end
local function seconds_text(seconds) return ('{00FF00}%ds{FFFFFF}'):format(seconds) end
local function target_text(target)
    return ('{%06X}%s{FFFFFF} (%d)'):format(target.color,plain_name(target.name),target.id)
end
local function snapshot(id)
    return {id=id,name=sampGetPlayerNickname(id),color=bit.band(sampGetPlayerColor(id) or -1,0xFFFFFF)}
end
local function cooldown() return math.max(60,cfg.cooldown[0]) end
local function remaining() return math.max(0,math.ceil(cooldown_until-os.clock())) end
local function playable()
    return sampGetGamestate()==3 and sampIsLocalPlayerSpawned() and not sampIsChatInputActive()
        and not sampIsDialogActive() and not isPauseMenuActive() and not MainWindow:is_open()
end

local function disable(mode)
    active[mode]=nil
    notify(labels[mode]..' has been {FF0000}disabled{FFFFFF}')
end

local function toggle(mode,args)
    args=Rules.trim(args or '')
    local id=tonumber(args)
    local current=active[mode]
    if current and (args=='' or current.id==id) then return disable(mode) end
    local previous=last_targets[mode]
    if args=='' and previous and sampIsPlayerConnected(previous.id) and sampGetPlayerNickname(previous.id)==previous.name then id=previous.id end
    if not id or id%1~=0 or id<0 or id>sampGetMaxPlayerId(false) or not sampIsPlayerConnected(id) then
        notify('Usage /'..commands[mode]..' [connected player ID]');return
    end
    local ok,my_id=sampGetPlayerIdByCharHandle(PLAYER_PED)
    if ok and id==my_id then return end
    local target=snapshot(id)
    active[mode]=target;last_targets[mode]=target
    notify(labels[mode]..' has been {00FF00}enabled{FFFFFF} on '..target_text(target)..' with '..seconds_text(cooldown())..' cooldown')
end

local function send(mode,target,hotkey)
    local seconds=cooldown()
    cooldown_until=os.clock()+seconds
    attempted_until=os.clock()+10
    last_mode=mode
    pending=hotkey and {mode=mode,target=target,seconds=seconds,expires=os.clock()+10} or nil
    sampSendChat(('/%s %d%s'):format(mode,target.id,mode=='defend' and ' 200' or ''))
end

local function nearby(filter,range)
    return Player:get_closest_player_id(range or 7,{function(id,ped)
        return ped~=PLAYER_PED and doesCharExist(ped) and sampIsPlayerConnected(id) and filter(id,ped)
    end})
end

local function try_target(mode)
    local target=active[mode]
    if not target then return false end
    if not sampIsPlayerConnected(target.id) or sampGetPlayerNickname(target.id)~=target.name then
        disable(mode);return false
    end
    if not nearby(function(id) return id==target.id end) then return false end
    send(mode,target,false)
    return true
end

local function choose_nearby(mode,suspects)
    local found,id=nearby(function(id,ped)
        if mode=='free' then return getCharModel(ped)==50 end
        return suspects[id]==plain_name(sampGetPlayerNickname(id)):lower()
    end,mode=='free' and Player.VEST_RANGE or nil)
    if found then send(mode,snapshot(id),true)
    else notify(mode=='free' and 'No nearby prisoner found.' or 'No nearby wanted player found.') end
end

local function nearest(mode)
    if remaining()>0 then notify('Lawyer CD: '..seconds_text(remaining()));return end
    local now=os.clock()
    if wanted and now<=wanted.expires then return end
    if mode=='free' then choose_nearby(mode);return end
    if now<manual_wanted_until then return end
    if now<next_wanted_at then
        if wanted_cache then choose_nearby(mode,wanted_cache) end
        return
    end
    wanted_cache=nil
    next_wanted_at=now+cooldown()
    wanted={expires=now+WANTED_REPLY_SECONDS}
    samp_send_hidden_command('wanted')
end

local function handle_wanted_reply(color,text)
    if not wanted or os.clock()>wanted.expires then return end
    if color==Colors.ORANGE and text=='__________WANTED LIST__________' then
        wanted.suspects={}
        return false
    end
    if color==Colors.WHITE then
        local name,id=text:match('^(.-) %((%d+)%)%:%s*%d+ outstanding charges?%.$')
        if id and wanted.suspects then
            wanted.suspects[tonumber(id)]=plain_name(name):lower()
            return false
        end
    end
    if color==Colors.WHITE and text=='No current wanted suspects.' then
        wanted_cache={}
    elseif color==Colors.ORANGE and text=='________________________________' and wanted.suspects then
        wanted_cache=wanted.suspects
    else
        return
    end
    wanted=nil
    if remaining()==0 and playable() then choose_nearby('defend',wanted_cache) end
    return false
end

local function handle_chat(color,text)
    local wait_seconds=text:match('^You must wait (%d+) seconds? before you can defend again!$')
    if wait_seconds and os.clock()<attempted_until then
        cooldown_until=math.max(cooldown_until,os.clock()+tonumber(wait_seconds)+1)
    end
    if (text=='You are not a Lawyer!' and (next(active) or wanted or os.clock()<attempted_until))
        or (wanted and os.clock()<=wanted.expires and text=="You're not a Lawyer / Cop / FBI!") then
        active={}
        pending,wanted=nil,nil
        wanted_cache=nil
        attempted_until,cooldown_until=0,0
        msg("You're not a {00FF00}lawyer{FFFFFF}, go get the job at {00FF00}Downtown Los Santos")
        return false
    end
    if handle_wanted_reply(color,text)==false then return false end
    if not pending or os.clock()>pending.expires then return end
    local name
    if pending.mode=='defend' then
        name=text:match('^%* You offered to defend (.-) for %$%d[%d,]*%.$')
    else
        name=text:match('^%*?%s*You have reduced (.-)\'s sentence by ')
            or text:match('^%*?%s*You have reduced (.-)\'s jail time by ')
            or text:match('^%*?%s*You reduced (.-)\'s sentence by ')
            or text:match('^%*?%s*You have freed (.-) from jail%.$')
    end
    if name and plain_name(name):lower()==plain_name(pending.target.name):lower() then
        local result=pending.mode=='defend' and ' has been lawyered' or ' had their time reduced'
        notify(labels[pending.mode]..', '..target_text(pending.target)..result..', with '..seconds_text(pending.seconds)..' cooldown')
        pending=nil
    end
end

function Lawyer:register()
    Config.load(path,cfg)
    if cfg.cooldown[0]==66 then cfg.cooldown[0]=70 end
    cfg.cooldown[0]=cooldown()
    for _,mode in ipairs({'defend','free'}) do
        local command=commands[mode]
        local bound=mode
        if sampIsChatCommandDefined and sampIsChatCommandDefined(command) then
            notify('/'..command..' is already registered. Leone Lawyer uses /leone'..command..' for this session.')
            command='leone'..command
        end
        sampRegisterChatCommand(command,function(args) toggle(bound,args) end)
        shared.hotkey_manager:register('lawyer_'..bound,cfg[bound].keys,function() nearest(bound) end)
    end
    shared.event_handler:register('SERVER_MESSAGE',function(color,text)
        return (wanted or pending or next(active) or os.clock()<attempted_until) and {color,Rules.trim(Rules.strip(text))}
    end,handle_chat)
    shared.event_handler:register('SEND_COMMAND',function(command)
        local name=command:match('^/(%S+)')
        return name and (name:lower()=='defend' or name:lower()=='free')
    end,function() attempted_until=os.clock()+10 end)
    shared.event_handler:register('SEND_COMMAND',function(command)
        return Rules.trim(command):lower()=='/wanted' and is_command_self_sent('wanted')
    end,function()
        -- The server provides no request ID. Give manual output priority when requests overlap.
        wanted=nil
        manual_wanted_until=os.clock()+WANTED_REPLY_SECONDS
    end)
    shared.event_handler:register('PED_TICK',function() return next(active)~=nil or wanted~=nil or pending~=nil end,function()
        local now=os.clock()
        if wanted and now>wanted.expires then wanted=nil;notify('Could not read the HZG wanted list.') end
        if pending and now>pending.expires then pending=nil end
        if remaining()>0 or wanted or not playable() then return end
        local first=last_mode=='defend' and 'free' or 'defend'
        if not try_target(first) then try_target(first=='defend' and 'free' or 'defend') end
    end)

    local function overlay_seconds()
        local seconds=remaining()
        return seconds==0 and Realign:is_preview('lawyer') and 3 or seconds
    end
    local overlay=Overlay.new(cfg.overlay,function()
        return Realign:is_preview('lawyer') or (cfg.overlay.display[0] and remaining()>0)
    end,function(self)
        local seconds=overlay_seconds()
        if seconds>0 then self:TextRGB(('{FFFFFF}%s Lawyer CD: {28DC40}%ds'):format(fa('CLOCK'),seconds)) end
    end)
    overlay.allowed_colors={['28DC40']=true}
end

function Lawyer:save_config() return Config.save(path,cfg) end
function Lawyer:get_overlay_config()return cfg.overlay end

function Lawyer:render()
    imgui.DrawChild('Lawyering',function(width)
        imgui.Text('Auto Lawyer - /al ID (type /al or same ID again to stop/start)')
        H.bind('Auto Lawyer nearest wanted','lawyer_defend',cfg.defend,width)
        imgui.Separator()
        imgui.Text('Auto Free - /afree ID (type /afree or same ID again to stop/start)')
        H.bind('Auto Free nearest prisoner','lawyer_free',cfg.free,width)
        imgui.Separator()
        imgui.Text('Cooldown on /afree and /al');imgui.SameLine(width-120);imgui.SetNextItemWidth(120)
        imgui.InputInt('##lawyer_cooldown',cfg.cooldown)
        cfg.cooldown[0]=cooldown()
        imgui.TextDisabled('The minimum cooldown is 1 minute. Add a few seconds to allow for lag or delay.')
        imgui.Separator()
        H.position_text(width,imgui.ToggleButtonWidth()+104+H.reset_size_width+2*imgui.GetStyle().ItemSpacing.x)
        H.reset_size_button({cfg.overlay},'lawyer')
        imgui.SameLine()
        if imgui.AnimButton('Position##lawyer',imgui.ImVec2(104,0)) then
            H.realign({cfg.overlay},'lawyer')
        end
        H.position_tip()
        imgui.SameLine();imgui.ToggleButton('##lawyer_overlay',cfg.overlay.display)
    end)
end

return Lawyer

end

package.preload['src.components.Misc'] = function()
-- Module: F:\2025\EDrive\dev\luapack\src\components\Misc.lua

local bit = require("bit")
local carboneum = require("src.core.Config")
local fa = require("fAwesome7")
local imgui = require("upmimgui")
local keys = require("game.keys")
local Timer = require("src.core.Timer")

local Colors = require("src.core.Colors")
local MainWindow = require("src.ui.MainWindow")
local Player = require("src.utils.Player")
local shared = require("src.shared")
local Rules = require('src.core.Rules')
local FriskWarning = require('src.components.FriskWarning')
local WeaponOffers = require('src.components.WeaponOffers')
local H = require('src.ui.Helpers')

local SPRUNK_WAIT_TIME = 0.050
local SPECIAL_ACTION_DRINK_SPRUNK = 23

local CONFIG_PATH = "config/Leone Menu/miscellaneous.json"

local default_data = {
    colorize_global = imgui.new.bool(false),
    paycheck_drops = WeaponOffers.drop_defaults(),
    font = {
        path = ""
    },
    auto_eject = {
        enabled = imgui.new.bool(true),
    },
    auto_accept_repair = {
        enabled = imgui.new.bool(true),
    },
    auto_accept_lawyer = {
        enabled = imgui.new.bool(true),
    },
    auto_pick_lock = {
        enabled = imgui.new.bool(true),
    },
    beacon_resolver = {
        enabled = imgui.new.bool(true),
    },
    portable_radio = {
        show_frequency = imgui.new.bool(true),
    },
    sprunk_spam = {
        enabled = imgui.new.bool(true),
    },
    sniper_frisk_sound = {
        enabled = imgui.new.bool(true),
    },
}

local _config = default_data

local _auto_eject_state = {
    timer = Timer.new(imgui.new.int(5)),
}

local _portable_radio = {
    current_frequency = 0,
}

local _sprunk_spam_state = {
    last = os.clock(),
}

local function holding_sprunk()
    local ok,id=sampGetPlayerIdByCharHandle(PLAYER_PED)
    return ok and sampGetPlayerSpecialAction(id)==SPECIAL_ACTION_DRINK_SPRUNK
end

local function handle_sprunk()
    local state=_sprunk_spam_state
    if not _config.sprunk_spam.enabled[0] or not holding_sprunk() then
        state.full,state.removed=false,false
        return
    end
    if sampIsChatInputActive() or sampIsDialogActive() or isPauseMenuActive() or MainWindow:is_open() then return end
    local health=getCharHealth(PLAYER_PED)
    if health>=5000000 then health=health-5000000 end
    if state.full or health>=100 then
        if not state.removed then
            state.removed=true
            setGameKeyState(keys.player.ENTERVEHICLE,255)
        end
    elseif not state.removed and os.clock()-state.last>=SPRUNK_WAIT_TIME then
        setGameKeyState(keys.player.FIREWEAPON,255)
        state.last=os.clock()
    end
end

local _vehicle_storage_state = {
    selected_slot = 0,
    selected_car = "",
}

local fonts = {
    list = {},
    selected = imgui.new.int(0),
}

local function get_system_fonts()
    local dirs = {
        getFolderPath(0x14),
        os.getenv('LOCALAPPDATA') .. '\\Microsoft\\Windows\\Fonts'
    }
    local exts = { '*.ttf', '*.otf' }
    local found = {}

    for _, dir in ipairs(dirs) do
        if dir then
            for _, ext in ipairs(exts) do
                local search, file = findFirstFile(dir .. '\\' .. ext)
                if search then
                    while file do
                        local full_path = dir .. '\\' .. file
                        table.insert(found, full_path)

                        file = findNextFile(search)
                    end
                    findClose(search)
                end
            end
        end
    end
    return found
end

local reconnect_request, retried_nickname
local function _force_recon(delay)
    local address,port=sampGetCurrentServerAddress()
    if not address or address=='' or not port or port==0 then return false end
    local request={}
    reconnect_request=request
    lua_thread.create(function()
        wait(delay * 1000)
        if reconnect_request~=request then return end
        reconnect_request=nil
        sampConnectToServer(address,port)
    end)
    return true
end

local function retry_rejected_nickname()
    if retried_nickname or reconnect_request then return end
    if _force_recon(0) then
        retried_nickname=true
        msg('Reconnecting...')
    end
end

local global_ranks={
    {'Ruby Donator','DA2A1F'},{'Sapphire Donator','2C7DE3'},{'Diamond Donator','00ABDA'},
    {'Junior Admin','00FF00'},{'General Admin','FDEE00'},{'Senior Admin','FFAA65'},{'Head Admin','D5010B'},
    {'Asst.Management','910055'},{'Asst.Manager','910055'},{'Asst. Management','910055'},{'Asst. Manager','910055'},
    {'Management','AE00A8'},{'Manager','AE00A8'},
    {'Junior Helper','33CCFF'},{'Senior Helper','33CCFF'},{'Head Helper','33CCFF'},
}

local function colorize_global_rank(text,color)
    local restore=string.format('{%06X}',bit.rshift(color,8))
    local position=1
    local function skip_colors()
        while true do
            local after=text:match('^({%x%x%x%x%x%x})()',position)
            if not after then return end
            restore=after
            position=position+#after
        end
    end
    skip_colors()
    position=text:match('^%(%(%s+()',position)
    if not position or not Rules.strip(text):match('%s+%)%)%s*$') then return text end
    skip_colors()
    local heading=text:sub(position):match('^(.-): ')
    if not heading then return text end
    for _,rank in ipairs(global_ranks) do
        local label,hex=rank[1],rank[2]
        if heading:sub(1,#label+1)==label..' ' and heading:sub(#label+2):match('%S') then
            return text:sub(1,position-1)..'{'..hex..'}'..label..restore..text:sub(position+#label)
        end
    end
    return text
end

local function resolve_beacons_in_text(text, color)
    if not _config.beacon_resolver.enabled[0] then
        return text
    end

    local function to_rp_name(nickname)
        return nickname:gsub("_", " ")
    end

    text = text:gsub("(%f[%w])([Bb])(%d+)%f[%W]", function(_, org_b, id)
        local player_id = tonumber(id)
        if player_id and sampIsPlayerConnected(player_id) then
            local player_name = sampGetPlayerNickname(player_id)
            local player_color = bit.band(sampGetPlayerColor(player_id), 0xFFFFFF)

            return string.format("%s%d {{%06x}%s%s}", org_b, player_id, player_color,
                to_rp_name(player_name), color)
        end

        return org_b .. id
    end)

    return text
end

local function add_chat_player_id(text)
    local position,name=text:match('^%*%* %(%d+%) [^:]- %b() ()([^:]+): .* %*%*%s*$')
    local advertisement=not name and text:sub(1,14)=='Advertisement:'
    if advertisement then
        name,position=text:match('^Advertisement:.*%- contact%s+([^(]-)()%s*%(')
        if not name then name,position=text:match('^Advertisement:.*%- contact%s+(.-)()%s*$') end
    end
    if not name then return text end

    local id=Player:get_player_id_by_name(Rules.trim(Rules.strip(name)):gsub('%s+','_'))
    if not id or id<0 then return text end

    local label=advertisement and (' [%d]'):format(id) or ('[%d] '):format(id)
    if #text+#label>144 then return text end
    return text:sub(1,position-1)..label..text:sub(position)
end

local function _register_event_handlers()

    shared.event_handler:register(
        "PED_TICK_IN_CAR",
        function(x, y, z, vehicle_handle, is_driver)
            if _config.auto_eject.enabled[0] and is_driver then
                return { vehicle_handle }
            end
            return false
        end,
        function(vehicle_handle)
            if getCarHealth(vehicle_handle) <= 250.0 then
                if _auto_eject_state.timer:is_ready() then
                    _auto_eject_state.timer:trigger()
                    local players_in_vehicle = {}

                    for target_player_id = 0, sampGetMaxPlayerId(true) do
                        if sampIsPlayerConnected(target_player_id) then
                            local ok, target_ped = sampGetCharHandleBySampPlayerId(target_player_id)
                            if ok and doesCharExist(target_ped) and isCharInCar(target_ped, vehicle_handle) then
                                table.insert(players_in_vehicle, target_player_id)
                            end
                        end
                    end

                    if #players_in_vehicle > 0 then
                        shared.notification:show("Ejecting players from the burning vehicle...",
                            shared.notification.types.INFO)

                        lua_thread.create(function()
                            for _, target_player_id in ipairs(players_in_vehicle) do
                                sampSendChat("/eject " .. target_player_id)
                                wait(750)
                            end
                        end)
                    end
                end
            end
        end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            if color == Colors.LIGHTBLUE and _config.auto_accept_repair.enabled[0] then
                local match = text:match(
                    "^%* Car Mechanic .- wants to repair your car for %$1, %(type %/accept repair%) to accept%.$")
                if match then
                    return true
                end
            end
            return false
        end,
        function()
            if isCharInAnyCar(PLAYER_PED) then
                sampSendChat("/accept repair")
            end
            return false
        end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(_, text)
            if not _config.auto_accept_lawyer.enabled[0] then return false end
            local offer=Rules.trim(Rules.strip(text))
            local price=offer:match('^%* Lawyer .+ wants to defend you for %$(%d[%d,]*), %(type /accept defense%) to accept%.$')
            return price and tonumber((price:gsub(',','')))==200
                and sampGetGamestate()==3 and sampIsLocalPlayerSpawned()
        end,
        function() sampSendChat('/accept defense') end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            if color == Colors.WHITE and _config.auto_pick_lock.enabled[0] and text == "You have failed to pick the lock!" then
                return true
            end
            return false
        end,
        function()
            sampSendChat("/picklock")
        end
    )

    shared.event_handler:register(
        "PED_TICK_ON_FOOT",
        function() return true end,
        handle_sprunk
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(_,text)
            return _config.sprunk_spam.enabled[0] and Rules.trim(Rules.strip(text))=='You already have full health.'
                and holding_sprunk()
        end,
        function() _sprunk_spam_state.full=true end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function() return true end,
        function(color, text)
            local updated=add_chat_player_id(text)
            if _config.beacon_resolver.enabled[0] then
                local last_hex_color
                for hex_color in text:gmatch("{%x%x%x%x%x%x}") do
                    last_hex_color = hex_color
                end
                local normal_color = last_hex_color or string.format("{%06X}", bit.rshift(color, 8))
                updated = resolve_beacons_in_text(updated, normal_color)
            end
            if _config.colorize_global[0] then updated=colorize_global_rank(updated,color) end
            if updated~=text then return { color, updated } end
        end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            if color == Colors.FREQUENCY then
                local frequency, player_name, content = text:match("^%*%* Radio %((%-?%d+) kHz%) %*%* (.-): (.+)$")
                if frequency and player_name and content then
                    return { color, tonumber(frequency), player_name, content }
                end
            end
            return false
        end,
        function(color, frequency, player_name, content)
            local raw_name = player_name:gsub(" ", "_")
            local player_id = Player:get_player_id_by_name(raw_name)

            local show_frequency=_config.portable_radio.show_frequency[0]
            if not player_id then
                if not show_frequency then return {color,'** Radio ** '..player_name..': '..content} end
                return
            end

            local player_color = bit.band(sampGetPlayerColor(player_id), 0xFFFFFF)
            local prefix=show_frequency and ('** Radio (%d kHz) ** '):format(frequency) or '** Radio ** '
            local text=prefix..string.format("{%06X}%s (%d){FFFFFF}: {6DFB6D}%s", player_color, player_name, player_id, content)

            local last_hex_color
            for hex_color in text:gmatch("{%x%x%x%x%x%x}") do
                last_hex_color = hex_color
            end
            local normal_color = last_hex_color or string.format("{%06X}", bit.rshift(color, 8))

            text = resolve_beacons_in_text(text, normal_color)

            return { color, text }
        end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            if color == Colors.WHITE then
                local frequency = text:match("^You have set the frequency of your portable radio to (%-?%d+) kHz%.$")
                if frequency then
                    return { tonumber(frequency) }
                end
            end
            return false
        end,
        function(frequency)
            if frequency == _portable_radio.current_frequency then
                return
            end

            _portable_radio.current_frequency = frequency
        end
    )


end

local function _register_commands()

    sampRegisterChatCommand(
        "recon",
        function(args)
            local delay = math.max(0,tonumber(args) or 0)

            retried_nickname=false
            if not _force_recon(delay) then return msg('No current server to reconnect to.') end

            local msg_text = delay == 0 and "Reconnecting..." or
                "Reconnecting in " .. delay .. " second" .. (delay == 1 and "..." or "s...")
            msg(msg_text)
        end
    )

    sampRegisterChatCommand(
        "name",
        function(args)
            if args == "" then
                return msg('Usage: /name <name>')
            end

            if not Player:is_valid_samp_name(args) then
                return msg("You have entered an invalid roleplay name.")
            end

            sampSetLocalPlayerName(args)
            retried_nickname=false
            if not _force_recon(0) then return msg('No current server to reconnect to.') end
            msg("Reconnecting with the name '" .. args .. "'.")
        end
    )

    sampRegisterChatCommand("dw", WeaponOffers.drop_held)

    sampRegisterChatCommand(
        "leone",
        function(args)
            if args == "cmds" then
                local visible_cmds = {}
                for cmd, _ in pairs(get_registered_commands()) do
                    table.insert(visible_cmds, cmd)
                end

                table.sort(visible_cmds)
                msg("{BE60F7}" .. #visible_cmds .. " registered commands{FFFFFF}:")

                local line = {}
                for i, cmd in ipairs(visible_cmds) do
                    table.insert(line, cmd)
                    if #line == 6 then
                        msg(table.concat(line, ", "))
                        line = {}
                    end
                end

                if #line > 0 then
                    msg(table.concat(line, ", "))
                end
            else
                if MainWindow:is_open() then
                    MainWindow:hide()
                else
                    MainWindow:show()
                end
            end
        end
    )
end

local Misc = {}

function Misc:register()
    carboneum.load(CONFIG_PATH, _config)
    _config.portable_radio.import_url = nil

    fonts.list = get_system_fonts()
    for i, font_path in ipairs(fonts.list) do
        if font_path == _config.font.path then
            fonts.selected[0] = i - 1
        end
    end

    _register_event_handlers()
    shared.event_handler:register('CONNECTION_REJECTED',function(reason)return reason==2 end,retry_rejected_nickname)
    shared.event_handler:register('SERVER_MESSAGE',function(_,text)
        return Rules.trim(Rules.strip(text)):lower():match('^connection rejected: unacceptable nickname[%s%.]*$')~=nil
    end,retry_rejected_nickname)
    shared.event_handler:register('SERVER_CONNECTED',function()return true end,function()
        retried_nickname=false
        reconnect_request=nil
    end)
    WeaponOffers.register_paycheck_drop(_config.paycheck_drops)
    _register_commands()
    FriskWarning.register(_config.sniper_frisk_sound.enabled)

    MainWindow:add_page("miscellaneous", {
        icon = fa("ELLIPSIS"),
        title = "Miscellaneous",
        icon_box_color = imgui.ImVec4(0.6, 0.6, 0.6, 1),
        render_function = function() Misc:render_ui_settings() end
    })
end

function Misc:get_config()
    return _config
end

function Misc:save_config()
    return carboneum.save(CONFIG_PATH, _config)
end

function Misc:render_portable_radio()
    imgui.DrawChild("Portable Radio", function(width)

        imgui.Text("Show frequency in chat messages")
        imgui.SameLine(width - imgui.ToggleButtonWidth())
        if imgui.ToggleButton("##show_frequency", _config.portable_radio.show_frequency) then
            Misc:save_config()
        end
        imgui.Separator()
        require("src.components.Extras"):render_radio(width)
    end)
end

function Misc:render_ui_settings()

    imgui.DrawChild("Font Selector", function(width)
        imgui.Text("Change font for on-screen elements")

        imgui.SameLine(width - 200)
        local current_font_name = (fonts.list[fonts.selected[0] + 1] or _config.font.path):match("[^\\]+$") or "Default"
        imgui.SetNextItemWidth(200)
        if imgui.BeginCombo("##font_selector", current_font_name) then
            for i, font_path in ipairs(fonts.list) do
                local name = font_path:match("[^\\]+$") or font_path
                local is_selected = (fonts.selected[0] == i - 1)

                if imgui.Selectable(name, is_selected) then
                    fonts.selected[0] = i - 1

                    local font_config = imgui.ImFontConfig()
                    imgui.GetIO().FontDefault = imgui.GetIO().Fonts:AddFontFromFileTTF(font_path, 18.0, font_config)

                    local icon_config = imgui.ImFontConfig()
                    icon_config.MergeMode = true
                    icon_config.GlyphMinAdvanceX = 16.0
                    imgui.GetIO().Fonts:AddFontFromMemoryCompressedBase85TTF(fa.get_font_data_base85('solid'), 16.0,
                        icon_config)
                end

                if is_selected then imgui.SetItemDefaultFocus() end
            end
            imgui.EndCombo()
        end

        imgui.SameLine(width - 200 - 50 - 10)
        if imgui.AnimButton(fa("FLOPPY_DISK"), imgui.ImVec2(50, 0)) then
            local selected_path = fonts.list[fonts.selected[0] + 1]
            if selected_path then
                _config.font.path = selected_path
            end
        end
    end)

    imgui.Dummy(imgui.ImVec2(0, 5))
    imgui.DrawChild("Automatization", function(width)

        imgui.Text("Automatically eject all players from vehicle when it catches fire")
        imgui.SameLine(width - imgui.ToggleButtonWidth())
        imgui.ToggleButton("##auto_eject", _config.auto_eject.enabled)

        imgui.Separator()

        imgui.Text("Automatically accept $1 repair offers from players")
        imgui.SameLine(width - imgui.ToggleButtonWidth())
        imgui.ToggleButton("##auto_accept_repair", _config.auto_accept_repair.enabled)
        imgui.Separator()

        imgui.Text('Automatically accept lawyer offered at $200')
        imgui.SameLine(width - imgui.ToggleButtonWidth())
        if imgui.ToggleButton('##auto_accept_lawyer', _config.auto_accept_lawyer.enabled) then Misc:save_config() end
        imgui.Separator()
        require("src.components.Extras"):render_repair(width)

        imgui.Separator()

        imgui.Text("Automatically retry picking a vehicle lock after a failed attempt")
        imgui.SameLine(width - imgui.ToggleButtonWidth())
        imgui.ToggleButton("##auto_pick_lock", _config.auto_pick_lock.enabled)

        imgui.Separator()

        imgui.Text("Spam LMB while holding a Sprunk can to quickly recover health")
        imgui.SameLine(width - imgui.ToggleButtonWidth())
        imgui.ToggleButton("##sprunk_spam", _config.sprunk_spam.enabled)
    end)

    imgui.Dummy(imgui.ImVec2(0, 5))
    imgui.DrawChild("Names & Colors", function(width)
        imgui.Text('Resolve player IDs when written as "B20" to their actual name instead')
        imgui.SameLine(width - imgui.ToggleButtonWidth())
        imgui.ToggleButton("##beacon_resolver", _config.beacon_resolver.enabled)
        imgui.Separator()
        if H.toggle('Colorize admin/donator status in Global Chat (/g)','global_rank_colors',_config.colorize_global,width) then
            Misc:save_config()
        end
    end)

    imgui.Dummy(imgui.ImVec2(0, 5))
    imgui.DrawChild("Frisking", function(width)
        imgui.Text("Play sound when frisking a player who has a sniper rifle")
        imgui.SameLine(width-imgui.ToggleButtonWidth()-85-imgui.GetStyle().ItemSpacing.x)
        if imgui.AnimButton(fa('PLAY')..' Play##sniper_warning',imgui.ImVec2(85,0)) then FriskWarning.play() end
        imgui.SameLine()
        imgui.ToggleButton("##sniper_frisk_sound", _config.sniper_frisk_sound.enabled)
        imgui.Separator()
        require("src.components.Extras"):render_frisk(width)
    end)

    imgui.Dummy(imgui.ImVec2(0, 5))
    require('src.components.Lawyer'):render()
    imgui.Dummy(imgui.ImVec2(0, 5))
    require("src.components.Extras"):render_random()
    require("src.components.Extras"):render_vehicles()
    WeaponOffers.render_paycheck_drop(_config.paycheck_drops,function() self:save_config() end)
end

return Misc

end

package.preload['src.components.Parachute'] = function()
-- Skip an actually selected parachute using the player's existing weapons.
local bit = require('bit')
local keys = require('game.keys').player
local MainWindow = require('src.ui.MainWindow')
local P = {}
P.__index = P

local PARACHUTE = 46
local PARACHUTE_SLOT = 11
local EQUIP_PLAYER_WEAPON = 0x60B460
local AIRCRAFT_EXIT_SECONDS = 2
local SELECTION_RETRY_SECONDS = 0.25
local FALL_ANIMATIONS = {
    'FALL_skyDive', 'FALL_SkyDive_Accel', 'FALL_skyDive_DIE',
    'FALL_skyDive_L', 'FALL_skyDive_R', 'PARA_open', 'PARA_open_O',
    'PARA_float', 'PARA_float_O', 'PARA_decel', 'PARA_decel_O',
    'PARA_steerL', 'PARA_steerL_O', 'PARA_steerR', 'PARA_steerR_O',
}

local function input_allowed()
    return not sampIsChatInputActive() and not sampIsDialogActive()
        and not sampIsCursorActive() and not isPauseMenuActive()
        and not isSampfuncsConsoleActive() and not MainWindow:is_open()
        and (not isPlayerControlLocked or not isPlayerControlLocked())
        and (not isGameWindowForeground or isGameWindowForeground())
end

local function falling()
    -- Catch a bail-out or drop before GTA blends into the skydiving animation.
    -- Height and downward movement keep an ordinary jump on the ground path.
    if isCharInAir and getCharHeightAboveGround and getCharVelocity and isCharInAir(PLAYER_PED)
        and getCharHeightAboveGround(PLAYER_PED) >= 2.1 then
        local _, _, vertical_speed = getCharVelocity(PLAYER_PED)
        if vertical_speed < 0 then return true end
    end
    for _, anim in ipairs(FALL_ANIMATIONS) do
        if isCharPlayingAnim(PLAYER_PED, anim) then return true end
    end
    return false
end

local function next_weapon(direction)
    for offset = 1, 12 do
        local slot = (PARACHUTE_SLOT + direction * offset) % 13
        if slot == 0 then return 0 end -- Fists are always available.
        local weapon, ammo = getCharWeaponInSlot(PLAYER_PED, slot + 1)
        if weapon > 0 and weapon ~= PARACHUTE and (ammo > 0 or slot == 1 or slot == 10 or slot == 12) then
            return weapon
        end
    end
    return 0
end

local function equip(weapon)
    -- 01B9 only queues a player weapon. On the verified GTA US build, use the
    -- same equip routine as GTA's weapon cycle and check its live code first.
    if callMethod and getCharPointer and readMemory
        and readMemory(EQUIP_PLAYER_WEAPON, 4, false) == 0x0FF18B56
        and readMemory(EQUIP_PLAYER_WEAPON + 4, 4, false) == 0x071886BE
        and bit.tobit(readMemory(EQUIP_PLAYER_WEAPON + 0x38, 4, false) or 0) == bit.tobit(0xFDADE3E8)
        and readMemory(0x5E61F0, 4, false) == 0x245C8B53
        and readMemory(0x5E6230, 4, false) == 0x07189E88 then
        local ped = getCharPointer(PLAYER_PED)
        if ped and ped ~= 0 then
            callMethod(EQUIP_PLAYER_WEAPON, ped, 1, 0, weapon)
            return
        end
    end
    setCurrentCharWeapon(PLAYER_PED, weapon)
end

function P.new(enabled, on_skip)
    return setmetatable({enabled = enabled, on_skip = on_skip, frame = 0}, P)
end

function P:input(direction)
    self.last_direction = direction
    self.cycle_ready = self.frame + 2
end

function P:window(message, wparam, lparam)
    if not self.enabled[0] then return end
    local direction
    if message == 0x20A then
        local delta = bit.rshift(wparam, 16)
        if delta >= 32768 then delta = delta - 65536 end
        if delta ~= 0 then direction = delta > 0 and -1 or 1 end
    elseif (message == 0x100 or message == 0x104) and bit.band(lparam or 0, 0x40000000) == 0 then
        if wparam == 0x51 then direction = -1 end
        if wparam == 0x45 then direction = 1 end
    end
    if direction and input_allowed() then
        self.window_frame = self.frame
        self:input(direction)
    end
end

function P:poll_controls()
    local left = isButtonPressed and isButtonPressed(PLAYER_HANDLE, keys.CYCLEWEAPONLEFT_SNIPERZOOMIN)
    local right = isButtonPressed and isButtonPressed(PLAYER_HANDLE, keys.CYCLEWEAPONRIGHT_SNIPERZOOMOUT)
    local q = isKeyDown and isKeyDown(0x51)
    local e = isKeyDown and isKeyDown(0x45)
    local wheel = getMousewheelDelta and getMousewheelDelta() or 0
    local direction
    if (left and not self.left) or (q and not self.q) then
        direction = -1
    elseif (right and not self.right) or (e and not self.e) then
        direction = 1
    elseif wheel ~= 0 then
        direction = wheel > 0 and -1 or 1
    end
    self.left, self.right, self.q, self.e = left, right, q, e
    return direction
end

function P:tick()
    self.frame = self.frame + 1
    if not self.enabled[0] or not doesCharExist(PLAYER_PED) or sampGetGamestate() ~= 3
        or not sampIsLocalPlayerSpawned()
        or (isCharDead and isCharDead(PLAYER_PED)) or (isCharInWater and isCharInWater(PLAYER_PED)) then
        self.cycle_ready, self.selection, self.last_weapon, self.last_direction = nil, nil, nil, nil
        self.in_aircraft, self.aircraft_exit_until = nil, nil
        return
    end
    if isCharInAnyCar(PLAYER_PED) then
        self.in_aircraft = isCharInFlyingVehicle and isCharInFlyingVehicle(PLAYER_PED)
        self.cycle_ready, self.selection, self.last_weapon, self.last_direction = nil, nil, nil, nil
        self.aircraft_exit_until = nil
        return
    end
    local now = os.clock()
    if self.in_aircraft then self.aircraft_exit_until = now + AIRCRAFT_EXIT_SECONDS end
    self.in_aircraft = nil
    local aircraft_exit = self.aircraft_exit_until and now < self.aircraft_exit_until
    if not aircraft_exit then self.aircraft_exit_until = nil end

    local direction = self:poll_controls()
    if not input_allowed() then
        self.cycle_ready, self.selection, self.last_weapon = nil, nil, nil
        return
    end
    -- A wheel notch can arrive through both paths. Keep the window event's
    -- direction if polling sees the same input on this frame.
    if direction and self.window_frame ~= self.frame - 1 then self:input(direction) end

    local current = getCurrentCharWeapon(PLAYER_PED)
    local previous = self.last_weapon
    self.last_weapon = current
    if current ~= PARACHUTE and getCharWeaponInSlot(PLAYER_PED, PARACHUTE_SLOT + 1) ~= PARACHUTE then
        self.selection = nil
        return
    end
    if falling() then
        self.cycle_ready, self.selection = nil, nil
        if aircraft_exit then self.aircraft_exit_until = now + AIRCRAFT_EXIT_SECONDS end
        -- Leave GTA's current selection alone while falling.
        return
    end

    local selection = self.selection
    if selection then
        if current == selection.weapon then
            self.aircraft_exit_until = nil
            self.on_skip()
        elseif current == PARACHUTE and now < selection.retry_at then
            return
        end
        self.selection = nil
    end
    if current ~= PARACHUTE then return end

    -- A newly selected chute confirms the cycle happened. If it was already
    -- held, give a fresh input one frame to cycle away on its own.
    local reached_chute = current == PARACHUTE and previous ~= nil and previous ~= PARACHUTE
    if not aircraft_exit and not reached_chute and self.cycle_ready and self.frame < self.cycle_ready then return end
    self.cycle_ready = nil

    local weapon = 0
    if not aircraft_exit then
        if self.last_direction then
            weapon = next_weapon(self.last_direction)
        elseif previous ~= nil and previous ~= PARACHUTE then
            -- PEMENU uses the previously active slot when there was no input.
            local left, right = next_weapon(-1), next_weapon(1)
            if previous == left then weapon = right
            elseif previous == right then weapon = left end
        end
    end

    equip(weapon)
    if getCurrentCharWeapon(PLAYER_PED) == weapon then
        self.last_weapon = weapon
        self.aircraft_exit_until = nil
        self.on_skip()
    else
        self.selection = {weapon = weapon, retry_at = now + SELECTION_RETRY_SECONDS}
    end
end

function P:register(event_handler)
    addEventHandler('onWindowMessage', function(...) self:window(...) end)
    event_handler:register('PED_TICK', function() return true end, function() self:tick() end)
end

return P

end

package.preload['src.components.PedCounter'] = function()
-- Module: F:\2025\EDrive\dev\luapack\src\components\PedCounter.lua

local carboneum = require("src.core.Config")
local fa = require("fAwesome7")
local imgui = require("upmimgui")

local MainWindow = require("src.ui.MainWindow")
local Overlay = require("src.ui.Overlay")

local CONFIG_PATH = "config/Leone Menu/pedcounter.json"

local default_data = {
    overlay = Overlay.setup_overlay_defaults(
        true,
        0.999,
        0.978,
        15,
        5,
        0,
        1,
        true,
        { 0, 0, 0, 0.588 },
        false,
        { 0, 0, 0, 0.588 }
    ),
}
default_data.overlay.display_outside_interiors = imgui.new.bool(true)
default_data.overlay.label_color = imgui.new.float[4](30/255, 51/255, 72/255, 1)
default_data.overlay.number_color = imgui.new.float[4](1, 1, 1, 1)
default_data.overlay.sync_text_colors = imgui.new.bool(false)

local _config = default_data

local PedCounter = {}

function PedCounter:get_active_slots()
    return sampGetPlayerCount(true) - 1
end

function PedCounter:register()
    carboneum.load(CONFIG_PATH, _config)

    MainWindow:add_page("ped_counter", {
        icon = fa("PERSON_WALKING"),
        title = "Ped Counter",
        icon_box_color = imgui.ImVec4(0.2, 0.7, 0.5, 1),
        render_function = PedCounter.render_ui_settings
    })
end

function PedCounter:get_config()
    return _config
end

function PedCounter:get_overlay_config()
    return _config.overlay
end

function PedCounter:save_config()
    return carboneum.save(CONFIG_PATH, _config)
end

local function draw_text_colors(width)
    local cfg = _config.overlay
    local color_x = width - imgui.GetFrameHeight()
    local sync_width = 65
    imgui.Separator()
    imgui.AlignTextToFramePadding()
    imgui.TextUnformatted("PEDS: text")
    imgui.SameLine(color_x - sync_width - imgui.GetStyle().ItemSpacing.x)
    local synced = cfg.sync_text_colors[0]
    if synced then imgui.PushStyleColor(imgui.Col.Button, imgui.GetStyle().Colors[imgui.Col.ButtonActive]) end
    if imgui.Button("Sync##ped_text_color", imgui.ImVec2(sync_width, 0)) then
        cfg.sync_text_colors[0] = not synced
        PedCounter:save_config()
    end
    if synced then imgui.PopStyleColor() end
    if imgui.IsItemHovered() then imgui.SetTooltip("Apply the PEDS: text color to the number as well.") end
    imgui.SameLine(color_x)
    imgui.ColorEdit4("##ped_label_color", cfg.label_color, imgui.ColorEditFlags.NoInputs)

    imgui.Separator()
    imgui.AlignTextToFramePadding()
    imgui.TextUnformatted("Number on the PEDS: text")
    imgui.SameLine(color_x)
    synced = cfg.sync_text_colors[0]
    imgui.BeginDisabled(synced)
    imgui.ColorEdit4("##ped_number_color", synced and cfg.label_color or cfg.number_color, imgui.ColorEditFlags.NoInputs)
    imgui.EndDisabled()
end

function PedCounter:render_ui_settings()
    imgui.DrawChild("Ped Counter", function(width)
        imgui.Text("Show overlay with active ped slot count")
        imgui.SameLine(width - imgui.ToggleButtonWidth())
        imgui.ToggleButton("##active_ped_slots", _config.overlay.display)

        if _config.overlay.display[0] then
            imgui.Separator()

            imgui.Text("Enable overlay outside interiors")
            imgui.SameLine(width - imgui.ToggleButtonWidth())
            imgui.ToggleButton("##ped_counter_outside_interiors", _config.overlay.display_outside_interiors)
        end
    end)

    if _config.overlay.display[0] then
        Overlay.render_overlay_settings(_config.overlay, "ped_counter", draw_text_colors)
    end
end

return PedCounter

end

package.preload['src.components.Phone'] = function()
-- One scoped phonebook request shared by SMS and calls.
local imgui=require('upmimgui')
local fa=require('fAwesome7')
local bit=require('bit')
local Colors=require('src.core.Colors')
local Config=require('src.core.Config')
local H=require('src.ui.Helpers')
local Player=require('src.utils.Player')
local R=require('src.core.Rules')
local shared=require('src.shared')
local Weapons=require('src.components.WeaponOffers')
local P={}
local cfg={show_id=imgui.new.bool(true),colorize=imgui.new.bool(true),hide_extra=imgui.new.bool(true),weapons=Weapons.defaults()}
local pending
local last_sms_at=-math.huge
local function normalized(name) return name:lower():gsub(" ","_") end
local function bad_player() msg("Player isn't logged in or ID/name is wrong, try again") end
local function lookup(recipient,message)
    if pending then return msg('Please wait for the current phone lookup.') end
    local id=Player:resolve_player_id(recipient)
    if not id then return end
    pending={id=id,name=sampGetPlayerNickname(id),message=message,deadline=os.clock()+6}
    samp_send_hidden_command('number',tostring(id))
end
function P:register()
    Config.load('config/Leone Menu/phone.json',cfg)
    Weapons:register(cfg.weapons,function() self:save_config() end)
    sampRegisterChatCommand('pm',function(args)
        local recipient,message=args:match('^(%S+)%s+(.+)$')
        if not recipient then return msg('USAGE: /pm [Player ID / Name] [Message]') end
        lookup(recipient,message)
    end)
    sampRegisterChatCommand('pcall',function(args)
        local recipient=R.trim(args or '')
        if recipient=='' then return msg('USAGE: /pcall [Player ID / Name]') end
        lookup(recipient)
    end)
    shared.event_handler:register('SERVER_CONNECTED',function() return true end,function() pending=nil end)
    shared.event_handler:register('SEND_COMMAND',function(command)
        return command:lower():match('^/sms%s+%-?%d+%s+%S')~=nil
    end,function() last_sms_at=os.clock() end)
    shared.event_handler:register('SERVER_MESSAGE',function(color,text) return {color,text} end,function(color,text)
        local plain=R.strip(text)
        if pending then
            local p=pending
            local name,number=plain:match('^%* (.-) %((%-?%d+)%)$')
            if os.clock()>p.deadline then
                pending=nil
                msg('Phone lookup timed out. Please try again.')
            elseif name and normalized(name)==normalized(p.name) then
                pending=nil
                if sampIsPlayerConnected(p.id) and sampGetPlayerNickname(p.id)==p.name then
                    if p.message then
                        last_sms_at=os.clock()
                        sampSendChat('/sms '..number..' '..p.message)
                    else
                        sampSendChat('/call '..number)
                    end
                else bad_player() end
                return false
            elseif plain=='Invalid player specified.' then pending=nil;bad_player();return false
            elseif plain:match('^%* You cannot find .- in the phonebook!$') then
                local who=plain:match('^%* You cannot find (.-) in the phonebook!$')
                if normalized(who)==normalized(p.name) then pending=nil;msg(string.format("%s ({1E3348}%d{FFFFFF}) doesn't own a phone",who,p.id));return false end
            end
        end
        if cfg.hide_extra[0] then
            if color==Colors.WHITE and plain=='Text message delivered.' then return false end
            local actor=plain:match('^%* (.+) takes out a cellphone%.$')
            if actor and os.clock()-last_sms_at<=2 then
                local ok,local_id=sampGetPlayerIdByCharHandle(PLAYER_PED)
                local own_name=ok and sampGetPlayerNickname(local_id)
                if own_name and normalized(actor)==normalized(own_name) then return false end
            end
        end
        if color~=Colors.YELLOW and color~=Colors.YELLOW2 then return end
        if not cfg.show_id[0] and not cfg.colorize[0] then return end
        local message,name,number=plain:match('^SMS: (.+), Sender: (.-) %((%-?%d+)%)$')
        if not message or (name=='MOLE' and number=='555') or name:find('[automated response]',1,true) then return end
        local id=Player:get_player_id_by_name(name:gsub(' ','_'))
        if not id or id<0 then return end

        local sender=name..' ('..number..')'
        local suffix=cfg.show_id[0] and (' [%d]'):format(id) or ''
        local add_id=suffix~='' and #plain+#suffix<=128
        local text_color=string.format('{%06X}',bit.rshift(color,8))
        local player_color=sampGetPlayerColor(id)
        local rgb=bit.band(player_color,0xFFFFFF)
        local add_color=cfg.colorize[0] and rgb~=0xFFFFFF and rgb~=0xFCFCFC
            and #plain+(add_id and #suffix or 0)+8<=128
        if not add_id and not add_color then return end
        if add_color then
            local tag=bit.tobit(player_color)==bit.tobit(0xAAFFF000) and '{FFD800}' or ('{%06X}'):format(rgb)
            sender=tag..sender
        end
        if add_id then sender=sender..' '..text_color..suffix:sub(2) end
        return {color,('SMS: %s, Sender: %s'):format(message,sender)}
    end)
    shared.event_handler:register('PED_TICK',function() return pending and os.clock()>pending.deadline end,function() pending=nil;msg('Phone lookup timed out. Please try again.') end)
    shared.event_handler:register('PLAYER_QUIT',function(id) return pending and pending.id==id end,function() pending=nil;bad_player() end)
    require('src.ui.MainWindow'):add_page('phone',{title='Phone & Weapons',icon=fa('MOBILE_SCREEN_BUTTON'),order=999,render_function=function() P:render_ui_settings() end})
end
function P:save_config() return Config.save('config/Leone Menu/phone.json',cfg) end
function P:render_ui_settings()
    imgui.DrawChild('Phone',function(width)
        H.toggle('Show Player ID','sms_id',cfg.show_id,width)
        imgui.Separator()
        H.toggle('Colorize Name','sms_color',cfg.colorize,width)
        imgui.Separator()
        H.toggle('Hide Extra Lines','sms_extra',cfg.hide_extra,width,'Removes cellphone emotes, text message delivered and other extra phone lines from chat.')
    end)
    imgui.DrawChild('SMS & Call Players',function()
        imgui.Text('CMD: /pm [Player ID / Name] [Message]')
        imgui.TextWrapped("You can use part of the player's name. If several players match, the menu lists their names and IDs before sending anything.")
        imgui.Separator()
        imgui.Text('CMD: /pcall [Player ID / Name]')
        imgui.TextWrapped("You can use part of the player's name. If several players match, the menu lists their names and IDs before calling anyone.")
    end)
    Weapons:render_ui_settings()
end
return P

end

package.preload['src.components.Points'] = function()
-- Module: F:\2025\EDrive\dev\luapack\src\components\Points.lua

local bit = require("bit")
local carboneum = require("src.core.Config")
local fa = require("fAwesome7")
local imgui = require("upmimgui")
local Timer = require("src.core.Timer")
local Rules = require("src.core.Rules")

local Colors = require("src.core.Colors")
local MainWindow = require("src.ui.MainWindow")
local Overlay = require("src.ui.Overlay")
local Player = require("src.utils.Player")
local shared = require("src.shared")

local CONFIG_PATH = "config/Leone Menu/points.json"

local default_data = {
    auto_capture = imgui.new.bool(false),
    overlay = Overlay.setup_overlay_defaults(
        true,
        0.015,
        0.375,
        14,
        6,
        1,
        2,
        true,
        { 0, 0, 0, 0.588 },
        true,
        { 0, 0, 0, 0.588 }
    ),
}
default_data.overlay.display_next_information = imgui.new.bool(true)

local _config = default_data

local _points = {}

local _active_point_war = {
    refresh_timer = Timer.new(imgui.new.int(45)),

    name = "",
    captured_by = "",
    time_left = 0,
}

local _last_nearby_point = {
    name = "",
    position = {
        x = 0.0,
        y = 0.0,
        z = 0.0,
    },
}

local function _detect_point(text, color, is_argb)

    local rgba_color = color
    if is_argb then
        local a = bit.band(bit.rshift(color, 24), 0xFF)
        local r = bit.band(bit.rshift(color, 16), 0xFF)
        local g = bit.band(bit.rshift(color, 8), 0xFF)
        local b = bit.band(color, 0xFF)
        rgba_color = bit.bor(bit.lshift(r, 24), bit.lshift(g, 16), bit.lshift(b, 8), a)
    end

    if rgba_color ~= Colors.YELLOW2 then
        return nil
    end

    local point = text:match("^(.-)\nOwner%: .-$")
    if not point then
        return nil
    end

    return point
end

local function _search_point_3d_text()
    for id = 0, 2048 do
        if sampIs3dTextDefined(id) then
            local text, color, pos_x, pos_y, pos_z, distance, ignoreWalls, player, vehicle = sampGet3dTextInfoById(id)
            local point = _detect_point(text, color, true)
            if point then
                _last_nearby_point.name = point
                _last_nearby_point.position.x = pos_x
                _last_nearby_point.position.y = pos_y
                _last_nearby_point.position.z = pos_z
            end
        end
    end
end

local function _end_point_war()
    if _active_point_war.name ~= "" then shared.event_handler:process("POINT_ENDED", _active_point_war.name) end
    _active_point_war.refresh_timer:pause()

    _active_point_war.name = ""
    _active_point_war.captured_by = ""
    _active_point_war.time_left = 0
end

local function _start_point_war(name, captured_by, time_left)
    _active_point_war.refresh_timer:resume()

    _active_point_war.name = name
    _active_point_war.captured_by = captured_by
    _active_point_war.time_left = time_left
end

local function _register_event_handlers()

    shared.event_handler:register(
        "CREATE_3D_TEXT",
        function(id, color, position, distance, testLOS, attachedPlayerId, attachedVehicleId, text)
            local point = _detect_point(text, color, false)
            if point then
                return { point, position }
            end

            return false
        end,
        function(point, position)
            _last_nearby_point.name = point
            _last_nearby_point.position.x = position.x
            _last_nearby_point.position.y = position.y
            _last_nearby_point.position.z = position.z
        end
    )

    shared.event_handler:register(
        "SHOW_DIALOG",
        function(id, style, title, button1, button2, text)
            if title == "{FFA500}Horizon Roleplay Points" then
                return { text }
            end
            return false
        end,
        function(text)
            local fetched_points = {}
            for name, owner, hours in text:gmatch("{FFA500}Name:{FFFFFF} (.-) {FFA500}| {FFA500}Owner:(.-) {FFA500}| {FFA500}Captured By:{FFFFFF} .- {FFA500}| {FFA500}Hours:{FFFFFF} (%d+)") do
                owner = owner:gsub("%s+", "", 1)

                table.insert(fetched_points, { name = name, owner = owner, hours = tonumber(hours), known = true })
            end

            for _, fetched_point in ipairs(fetched_points) do
                if not _points[fetched_point.name] then
                    _points[fetched_point.name] = fetched_point
                else
                    _points[fetched_point.name].owner = fetched_point.owner
                    _points[fetched_point.name].hours = fetched_point.hours
                end

                if fetched_point.hours == 0 and _active_point_war.refresh_timer:is_paused() then
                    samp_send_hidden_command("pointinfo")
                end
            end

            return is_command_self_sent("points")
        end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            if color == Colors.YELLOW and _config.auto_capture[0] and not Player:is_on_admin_duty() then
                local point_name = text:match("^(.-) has become available for capture%.$")
                if point_name then
                    return { point_name }
                end
            end
            return false
        end,
        function(point_name)
            if point_name == _last_nearby_point.name then
                local px, py, pz = getCharCoordinates(PLAYER_PED)

                if is_within_distance_3d(px, py, pz, _last_nearby_point.position.x, _last_nearby_point.position.y, _last_nearby_point.position.z, 5.0) then
                    sampSendChat("/capture")
                end
            end
        end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            if color == Colors.YELLOW then
                local point, captured_by = text:match("^.- has taken control of the (.-) for (.-)%.$")
                if point and captured_by and (_points[point] or Rules.point_code(point)) then
                    return { point, captured_by }
                end
            end
            return false
        end,
        function(point, captured_by)
            _points[point] = { name = point, owner = captured_by, hours = 25, known = true }

            _end_point_war()
            require('src.core.CaptureRequests').after_capture()
        end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            return color == Colors.GRAD2 and not _active_point_war.refresh_timer:is_paused() and text == "No family has capped the point or the point is not ready to be capped."
        end,
        function()
            _end_point_war()

            return is_command_self_sent("pointinfo")
        end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            return color == Colors.NEWS and text == "Point Info:"
        end,
        function()
            return is_command_self_sent("pointinfo")
        end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            if color == Colors.WHITE then
                local point_name, captured_by, time_left = text:match(
                    "^%* (.-) | Capper: .- | .-: (.-) | Time left: (.-)$")

                if point_name and captured_by and time_left then
                    if _points[point_name] or Rules.point_code(point_name) then
                        return { point_name, captured_by, time_left }
                    end
                end
            end
            return false
        end,
        function(point_name, captured_by, time_left)
            if time_left == "Less than 1 minute" then
                time_left = 1
            else
                time_left = tonumber(time_left:match("(%d+)")) or 0
            end

            _start_point_war(point_name, captured_by, time_left)

            return is_command_self_sent("pointinfo")
        end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            if color == Colors.YELLOW then
                local point_name, captured_by = text:match(
                    "^.- is attempting to take over of the (.-) for (.-), they'll own it in 10 minutes.$")

                if point_name and captured_by then
                    if _points[point_name] or Rules.point_code(point_name) then
                        return { point_name, captured_by }
                    end
                end
            end
            return false
        end,
        function(point_name, captured_by)
            _start_point_war(point_name, captured_by, 10)
        end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            return color == Colors.WHITE and text:match("^The time is now %d+:00+%.$")
        end,
        function()
            for _, point in pairs(_points) do
                if point.hours > 0 then
                    point.hours = point.hours - 1
                end
            end
        end
    )
end

local function _register_commands()
    sampRegisterChatCommand(
        "acapp",
        function()
            _config.auto_capture[0] = not _config.auto_capture[0]
            msg(string.format("Auto Cap Point has been %s{FFFFFF}.",
                _config.auto_capture[0] and "{6DFB6D}enabled" or "{FF0000}disabled"))
        end
    )
end

local Points = {}

function Points:get_active_point()
    return _active_point_war
end

function Points:get_next_point()
    return Rules.next_capture(_points, _active_point_war.name, 25)
end

function Points:get_point_data(name)
    return _points[name]
end

function Points:update_snapshot()
    return require('src.core.UpdateHandoff').snapshot(_points,_active_point_war)
end

function Points:register()
    carboneum.load(CONFIG_PATH, _config)
    -- Automatic captures require a fresh opt-in after each script load.
    _config.auto_capture[0] = false

    shared.event_handler:register("SERVER_CONNECTED", function() return true end, function()
        _points = {}
        _active_point_war.refresh_timer:pause()
        _active_point_war.name = ""
        _active_point_war.captured_by = ""
        _active_point_war.time_left = 0
    end)
    -- Availability is visible even when automatic capture is disabled.
    shared.event_handler:register("SERVER_MESSAGE", function(color, text)
        if color ~= Colors.YELLOW then return false end
        local name = Rules.strip(text):match("^(.-) has become available for capture%.$")
        if name and _points[name] then return { name } end
    end, function(name)
        _points[name].known, _points[name].hours = true, 0
    end)
    _register_event_handlers()
    _register_commands()

    _search_point_3d_text()

    _active_point_war.refresh_timer:pause()
    local state=shared.update_session
    if not (state and require('src.core.UpdateHandoff').restore(state.points,_points,true,_start_point_war)) then
        samp_send_hidden_command("points")
    end


end

function Points:get_config()
    return _config
end

function Points:get_overlay_config()
    return _config.overlay
end

function Points:save_config()
    return carboneum.save(CONFIG_PATH, _config)
end

function Points:render_ui_settings()
    imgui.DrawChild("Points", function(width)
        imgui.Text("Show upcoming point war info")
        imgui.SameLine(width - imgui.ToggleButtonWidth())
        imgui.ToggleButton("##points_overlay_upcoming_war", _config.overlay.display_next_information)

        imgui.Separator()

        imgui.Text("Show active point war info")
        imgui.SameLine(width - imgui.ToggleButtonWidth())
        imgui.ToggleButton("##points_overlay_active_war", _config.overlay.display)
        imgui.Separator()
        imgui.Text("Automatically capture points as soon as they become available - /acapp")
        imgui.SameLine(width - imgui.ToggleButtonWidth())
        imgui.ToggleButton("##points_auto_capture", _config.auto_capture)
    end)


end

return Points

end

package.preload['src.components.Regroup'] = function()
local imgui=require('upmimgui')
local R=require('src.core.Rules')
local Player=require('src.utils.Player')
local Find=require('src.components.Find')
local shared=require('src.shared')
local G={rows={},visible=false,open=false,requests={}}
local RADIUS=math.sqrt((2314.0879-2260.5500)^2+(-1143.3927+1235.4124)^2)
G.radius=RADIUS
local function name_key(name) return R.trim(R.strip(name)):lower():gsub('_',' ') end
local function same_player(row)
    return row.id and sampIsPlayerConnected(row.id) and name_key(sampGetPlayerNickname(row.id))==name_key(row.name)
end
local function collecting_here(snapshot)
    if not doesCharExist(PLAYER_PED) or not sampIsLocalPlayerSpawned() or getActiveInterior()~=snapshot.interior then return false end
    local x,y=getCharCoordinates(PLAYER_PED)
    return (x-snapshot.x)^2+(y-snapshot.y)^2<=25
end
local function can_mass_mention()
    return G.rank==5 or G.rank==6
end

function G:run()
    if self.collect then return end
    self.rows={};self.error=nil;self.pending=nil;self.mass=nil;self.rank=nil
    self.open=true;self.visible=true
    if not doesCharExist(PLAYER_PED) or not sampIsLocalPlayerSpawned() or sampGetGamestate()~=3 then
        self.error='Wait until you have spawned, then run /rgcheck again.';return
    end
    local x,y=getCharCoordinates(PLAYER_PED)
    local snapshot={x=x,y=y,interior=getActiveInterior(),nearby={},members={},started=os.clock()}
    for id=0,sampGetMaxPlayerId(false) do
        if sampIsPlayerConnected(id) then
            local streamed,ped=sampGetCharHandleBySampPlayerId(id)
            if streamed and doesCharExist(ped) then
                local px,py=getCharCoordinates(ped)
                if (px-x)^2+(py-y)^2<=RADIUS^2 then snapshot.nearby[name_key(sampGetPlayerNickname(id))]=true end
            end
        end
    end
    local me,id=sampGetPlayerIdByCharHandle(PLAYER_PED)
    if me then
        snapshot.local_name=name_key(sampGetPlayerNickname(id))
        snapshot.nearby[snapshot.local_name]=true
    end
    self.collect=snapshot
    samp_send_hidden_command('members')
end

local function finish_members()
    local snapshot=G.collect
    G.collect=nil
    if not collecting_here(snapshot) then G.error='You moved while checking. Run /rgcheck again.';return end
    if not snapshot.header or not snapshot.last then G.error='Could not read /members. Run /rgcheck again.';return end
    G.rank=snapshot.rank
    for key,row in pairs(snapshot.members) do
        if not snapshot.nearby[key] and not row.jailed then
            row.id=Player:get_player_id_by_name(row.name:gsub(' ','_'))
            if row.id then G.rows[#G.rows+1]=row end
        end
    end
    table.sort(G.rows,function(a,b)return name_key(a.name)<name_key(b.name)end)
end

function G:find(row)
    if Find:cooldown_remaining()>0 then return end
    -- A member can reconnect under a different ID while this list is open.
    local id=Player:get_player_id_by_name(row.name:gsub(' ','_'))
    if not id then row.location='Offline';row.result='failed';return end
    row.id=id
    if not Find:find_once(id) then return end
    row.location='Finding...';row.result='pending'
    local request={row=row,waiting=true}
    self.requests[name_key(row.name)]=request
    self.pending=request
end

local function complete(request,location,result)
    request.row.location=location;request.row.result=result
    request.waiting=false;request.quiet_until=os.clock()+60
    if G.pending==request then G.pending=nil end
end

local function find_result(text)
    local own=text:match('^SMS: I need the where%-abouts of (.-), Sender: ')
    if own and G.requests[name_key(own)] then return false end
    local name,where=text:match('^(.-) has been last seen at (.-)%.$')
    if not name then name,where=text:match('^SMS: Sources last seen (.-) go inside (.-), Sender: Unknown%.$') end
    local missing=text:match("^SMS: I can't find any liable sources for (.-), they're inside somewhere, Sender: Unknown%.$")
    local request=(name or missing) and G.requests[name_key(name or missing)]
    if request and request.waiting then
        complete(request,where or "Can't find",where and 'found' or 'failed')
        return false
    end
    local pending=G.pending
    if not pending then return end
    if text=="You can't find that person as they're hidden in one of their turfs." then
        complete(pending,"Can't find",'failed')
        return false
    elseif text=='You have already searched for someone - wait a little.' then
        complete(pending,'Cooldown - try again','pending')
        return false
    elseif text=='You are not a detective.' then
        complete(pending,'Detective job required','failed')
        return false
    end
end

function G:mention()
    if not can_mass_mention() or self.mass or self.collect or #self.rows==0 then return end
    local names,batches={},{}
    for _,row in ipairs(self.rows) do
        if same_player(row) then names[#names+1]=row.name end
    end
    table.sort(names,function(a,b)return #a==#b and a<b or #a>#b end)
    for _,name in ipairs(names)do
        local placed=false
        for i,line in ipairs(batches)do
            if #line+2+#name<=77 then batches[i]=line..', '..name;placed=true;break end
        end
        if not placed then batches[#batches+1]=name end
    end
    if #batches==0 then return end
    local posts={}
    for _,line in ipairs(batches)do posts[#posts+1]='/f '..line end
    posts[#posts+1]='/f YOU ARE NOT AT THE REGROUP, GET HERE ASAP'
    self.mass={posts=posts,index=1,next=0}
end

function G:register()
    sampRegisterChatCommand('rgcheck',function()self:run()end)
    shared.event_handler:register('SERVER_MESSAGE',function(_,text)return {text}end,function(text)
        local snapshot=self.collect
        local plain=R.trim(R.strip(text))
        if snapshot and os.clock()-snapshot.started<=6 then
            if plain=='Members Online:' then snapshot.header=true;return false end
            if snapshot.header then
                local color,name,rank=text:match('^%* .- {(%x%x%x%x%x%x)}(.-){%x%x%x%x%x%x}%s+%((%d+)%)')
                if name then
                    color=color:upper();name=R.trim(R.strip(name))
                    local key=name_key(name)
                    if key==snapshot.local_name then snapshot.rank=tonumber(rank) end
                    snapshot.members[key]={name=name,jailed=color=='FF8000' or color=='6F570E'}
                    snapshot.last=os.clock();return false
                end
            end
        end
        return find_result(plain)
    end)
    shared.event_handler:register('SEND_COMMAND',function(command)
        return R.trim(command):lower()=='/members' and is_command_self_sent('members')
    end,function()self.collect=nil;self.error='Manual /members opened. Run /rgcheck again to refresh.'end)
    shared.event_handler:register('PED_TICK',function()return true end,function()
        local now=os.clock()
        if self.collect and ((self.collect.last and now-self.collect.last>=0.7) or now-self.collect.started>=6) then finish_members() end
        for key,request in pairs(self.requests) do
            if request.waiting and not same_player(request.row) then
                complete(request,'Offline','failed')
            elseif not request.waiting and now>=request.quiet_until then self.requests[key]=nil end
        end
        local mass=self.mass
        if mass and now>=mass.next then
            sampSendChat(mass.posts[mass.index]);mass.index=mass.index+1;mass.next=now+1
            if mass.index>#mass.posts then self.mass=nil end
        end
    end)
    imgui.OnFrame(function()return self.visible end,function()self:render()end)
end

local function draw_locked_mass_mention(size)
    imgui.PushStyleColor(imgui.Col.Button,imgui.ImVec4(0.30,0.30,0.30,1))
    imgui.BeginDisabled()
    imgui.Button('Mass mention',size)
    imgui.EndDisabled()
    imgui.PopStyleColor()

    local min,max=imgui.GetItemRectMin(),imgui.GetItemRectMax()
    imgui.GetWindowDrawList():AddLine(imgui.ImVec2(min.x+8,max.y-6),imgui.ImVec2(max.x-8,min.y+6),
        imgui.GetColorU32(imgui.ImVec4(1,0.22,0.22,0.85)),2)
end

function G:render()
    if self.open then imgui.OpenPopup('Regroup checker');self.open=false end
    local display=imgui.GetIO().DisplaySize
    imgui.SetNextWindowSize(imgui.ImVec2(math.min(550,display.x-32),math.min(650,display.y-48)),imgui.Cond.Always)
    if not imgui.BeginPopupModal('Regroup checker',nil,imgui.WindowFlags.NoResize+imgui.WindowFlags.NoScrollbar)then return end
    if self.collect then imgui.Text('Checking online members and your current area...') end
    if self.error then imgui.TextWrapped(self.error) end
    imgui.TextWrapped('Uses players currently streamed around you. Check uncertain names before using Mass mention.')
    local remaining=Find:cooldown_remaining()
    if remaining>0 then imgui.Text(('Find cooldown: %d seconds'):format(remaining)) end
    local height=math.max(80,imgui.GetContentRegionAvail().y-62)
    imgui.BeginChild('regroup_members',imgui.ImVec2(0,height),false)
    if not self.collect and not self.error and #self.rows==0 then imgui.Text('All online members checked are nearby.') end
    for i,row in ipairs(self.rows)do
        imgui.PushID(i)
        local button_x=imgui.GetCursorPosX()+imgui.GetContentRegionAvail().x-70
        imgui.BeginGroup()
        imgui.AlignTextToFramePadding()
        imgui.Text(('%s (%d)'):format(row.name,row.id))
        if row.location then
            local end_x=imgui.GetItemRectMax().x-imgui.GetWindowPos().x
            if end_x+imgui.GetStyle().ItemSpacing.x+imgui.CalcTextSize(row.location).x<button_x-8 then imgui.SameLine() end
            local color=row.result=='found' and imgui.ImVec4(0,1,0,1)
                or row.result=='pending' and imgui.ImVec4(1,0.5,0,1) or imgui.ImVec4(1,0,0,1)
            imgui.PushTextWrapPos(button_x-8)
            imgui.TextColored(color,row.location)
            imgui.PopTextWrapPos()
        end
        imgui.EndGroup()
        imgui.SameLine(button_x)
        if imgui.AnimButton('Find',imgui.ImVec2(70,0))then self:find(row)end
        if imgui.IsItemHovered() and remaining>0 then imgui.SetTooltip(('Cooldown: %d seconds'):format(remaining))end
        imgui.Separator();imgui.PopID()
    end
    imgui.EndChild();imgui.Separator()
    local mention_size=imgui.ImVec2(150,38)
    if can_mass_mention() then
        if imgui.AnimButton('Mass mention',mention_size) and #self.rows>0 and not self.collect and not self.mass then
            imgui.OpenPopup('Confirm mass mention')
        end
    else
        draw_locked_mass_mention(mention_size)
    end
    if imgui.IsItemHovered(imgui.HoveredFlags.AllowWhenDisabled) then
        imgui.SetTooltip('Only Rank 5 and Rank 6 are allowed to use this feature')
    end
    imgui.SameLine()
    if imgui.AnimButton('Close',imgui.ImVec2(150,38))then self.visible=false;imgui.CloseCurrentPopup()end
    if imgui.BeginPopupModal('Confirm mass mention',nil,imgui.WindowFlags.AlwaysAutoResize)then
        imgui.TextColored(imgui.ImVec4(1,0,0,1),'WARNING, this function spams every persons name, it may mute you')
        if imgui.AnimButton('Yes',imgui.ImVec2(100,0))then self:mention();imgui.CloseCurrentPopup()end
        imgui.SameLine();if imgui.AnimButton('No',imgui.ImVec2(100,0))then imgui.CloseCurrentPopup()end
        imgui.EndPopup()
    end
    imgui.EndPopup()
end
return G

end

package.preload['src.components.Turfs'] = function()
-- Module: F:\2025\EDrive\dev\luapack\src\components\Turfs.lua

local carboneum = require("src.core.Config")
local fa = require("fAwesome7")
local imgui = require("upmimgui")
local Timer = require("src.core.Timer")
local Rules = require("src.core.Rules")

local Colors = require("src.core.Colors")
local MainWindow = require("src.ui.MainWindow")
local Overlay = require("src.ui.Overlay")
local Player = require("src.utils.Player")
local shared = require("src.shared")

local CONFIG_PATH = "config/Leone Menu/turfs.json"

local default_data = {
    auto_capture = imgui.new.bool(false),
    spam_capture = imgui.new.bool(false),
    spam_interval = imgui.new.float(10),

    overlay = Overlay.setup_overlay_defaults(
        true,
        0.015,
        0.34,
        14,
        6,
        1,
        2,
        true,
        { 0, 0, 0, 0.588 },
        true,
        { 0, 0, 0, 0.588 }
    ),
}
default_data.overlay.display_next_information = imgui.new.bool(true)
default_data.overlay.display_war_information = imgui.new.bool(true)

local _config = default_data

local _turfs = {
    ["East Beach"] = { min_x = 2725.0, min_y = -1140.5, max_x = 2962.0, max_y = -1645.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Las Colinas"] = { min_x = 1852.0, min_y = -939.5, max_x = 2961.0, max_y = -1140.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Playa del Seville"] = { min_x = 2568.0, min_y = -1645.5, max_x = 2962.0, max_y = -2162.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Los Flores"] = { min_x = 2570.0, min_y = -1140.5, max_x = 2725.0, max_y = -1644.5, owner = "{2641FE}Neutral", hours = 0 },
    ["East Los Santos East"] = { min_x = 2434.0, min_y = -1140.5, max_x = 2572.0, max_y = -1589.5, owner = "{2641FE}Neutral", hours = 0 },
    ["East Los Santos West"] = { min_x = 2291.0, min_y = -1140.5, max_x = 2434.0, max_y = -1589.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Jefferson"] = { min_x = 2063.0, min_y = -1140.5, max_x = 2292.0, max_y = -1588.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Glen Park"] = { min_x = 1822.0, min_y = -1143.5, max_x = 2062.0, max_y = -1588.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Ganton"] = { min_x = 2202.0, min_y = -1588.5, max_x = 2570.0, max_y = -1741.5, owner = "{2641FE}Neutral", hours = 0 },
    ["North Willowfield"] = { min_x = 2202.0, min_y = -1739.5, max_x = 2570.0, max_y = -1932.5, owner = "{2641FE}Neutral", hours = 0 },
    ["South Willowfield"] = { min_x = 2202.0, min_y = -1931.5, max_x = 2570.0, max_y = -2162.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Idlewood"] = { min_x = 1822.0, min_y = -1588.5, max_x = 2202.0, max_y = -1953.5, owner = "{2641FE}Neutral", hours = 0 },
    ["El Corona"] = { min_x = 1687.0, min_y = -1954.5, max_x = 2201.0, max_y = -2161.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Little Mexico"] = { min_x = 1687.0, min_y = -1601.5, max_x = 1821.0, max_y = -1954.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Commerce"] = { min_x = 1342.0, min_y = -1491.5, max_x = 1821.0, max_y = -1601.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Pershing Square"] = { min_x = 1316.0, min_y = -1601.5, max_x = 1687.0, max_y = -1873.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Verdant Bluffs"] = { min_x = 917.0, min_y = -1873.5, max_x = 1686.0, max_y = -2162.5, owner = "{2641FE}Neutral", hours = 0 },
    ["LSI Airport"] = { min_x = 953.0, min_y = -2162.5, max_x = 2178.0, max_y = -2786.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Ocean Docks"] = { min_x = 2178.0, min_y = -2162.5, max_x = 2961.0, max_y = -2785.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Downtown Los Santos"] = { min_x = 1342.0, min_y = -1143.5, max_x = 1823.0, max_y = -1491.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Mulholland Intersection"] = { min_x = 1347.0, min_y = -933.5, max_x = 1852.0, max_y = -1143.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Temple"] = { min_x = 631.0, min_y = -933.5, max_x = 1347.0, max_y = -1142.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Mulholland"] = { min_x = 631.0, min_y = -667.5, max_x = 1582.0, max_y = -933.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Market"] = { min_x = 917.0, min_y = -1142.5, max_x = 1342.0, max_y = -1602.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Vinewood"] = { min_x = 631.0, min_y = -1142.5, max_x = 917.0, max_y = -1403.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Marina"] = { min_x = 631.0, min_y = -1403.5, max_x = 918.0, max_y = -1742.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Verona Beach"] = { min_x = 917.0, min_y = -1601.5, max_x = 1316.0, max_y = -1873.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Richman"] = { min_x = 59.0, min_y = -933.5, max_x = 631.0, max_y = -1295.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Rodeo"] = { min_x = 59.0, min_y = -1295.5, max_x = 631.0, max_y = -1742.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Santa Maria Beach"] = { min_x = 60.0, min_y = -1742.5, max_x = 918.0, max_y = -2107.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Dillimore"] = { min_x = 555.0, min_y = -396.0, max_x = 866.0, max_y = -667.0, owner = "{2641FE}Neutral", hours = 0 },
    ["Blueberry"] = { min_x = 78.0, min_y = 79.0, max_x = 393.0, max_y = -205.0, owner = "{2641FE}Neutral", hours = 0 },
    ["Montgomery"] = { min_x = 1120.0, min_y = 506.5, max_x = 1527.0, max_y = 120.5, owner = "{2641FE}Neutral", hours = 0 },
    ["Palomino Creek"] = { min_x = 2094.0, min_y = 276.5, max_x = 2575.0, max_y = -158.5, owner = "{2641FE}Neutral", hours = 0 },
}

local _active_turf_war = {
    refresh_timer = Timer.new(imgui.new.float(45)),

    name = "",
    captured_by = "",
    time_left = 0,
}

local spam_capture_timer = Timer.new(_config.spam_interval)

local Turfs = {}

local function _send_system_priority_command(command)
    local bs = raknetNewBitStream()
    raknetBitStreamWriteInt32(bs, #command)
    raknetBitStreamWriteString(bs, command)
    raknetSendRpcEx(50, bs, 0, 8, 0, false)
    raknetDeleteBitStream(bs)
end

local function turf_page(title)
    if type(title)~='string' then return end
    local plain=Rules.trim(Rules.strip(title))
    if plain=='Horizon Roleplay Turfs' then return 1,1 end
    local page,total=plain:match('^Horizon Roleplay Turfs%s*%-%s*Page%s+(%d+)%s*/%s*(%d+)$')
    page,total=tonumber(page),tonumber(total)
    if page and page>=1 and page<=total then return page,total end
end

local function read_turfs(id,page,total,text)
    -- Parse each row separately. Color tags around the labels and values
    -- vary, and a damaged row must not borrow hours from the following row.
    local found,available=0,false
    for line in text:gmatch('[^\r\n]+') do
        local row=Rules.strip(line):gsub('%s+',' ')
        local name,owner,hours=row:match('Name:%s*([^|]-)%s*|%s*Owner:%s*([^|]-)%s*|%s*Captured By:[^|]*|%s*Hours:%s*(%d+)')
        local turf=_turfs[name]
        if turf and owner~='' then
            turf.owner=owner=='Neutral' and '{2641FE}Neutral' or owner
            turf.hours,turf.known=tonumber(hours),true
            found=found+1
            if turf.hours==0 then available=true end
        end
    end
    local manual=is_command_self_sent('turfs')
    if require('src.core.CaptureRequests').turf_page(page,total,found>0,manual) then
        sampSendDialogResponse(id,1,1,'')
    end
    if available and _active_turf_war.refresh_timer:is_paused() then
        samp_send_hidden_command('turfinfo')
    end
    return manual
end

local function _end_turf_war()
    _active_turf_war.refresh_timer:pause()

    _active_turf_war.name = ""
    _active_turf_war.captured_by = ""
    _active_turf_war.time_left = 0
end

local function _start_turf_war(name, captured_by, time_left)
    _active_turf_war.refresh_timer:resume()

    _active_turf_war.name = name
    _active_turf_war.captured_by = captured_by
    _active_turf_war.time_left = time_left
end

local function _register_event_handlers()

    shared.event_handler:register(
        "SHOW_DIALOG",
        function(id, style, title, button1, button2, text)
            local page,total=turf_page(title)
            if page and type(text)=='string' then return {id,page,total,text} end
        end,
        read_turfs
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            if color == Colors.YELLOW and _config.auto_capture[0] and not Player:is_on_admin_duty() then
                local turf_name = text:match("^(.-) has become available for capture%.$")
                if turf_name then
                    return { turf_name }
                end
            end
            return false
        end,
        function(turf_name)
            local px, py, pz = getCharCoordinates(PLAYER_PED)
            local current_turf_name = Turfs:get_current_turf(px, py)

            if current_turf_name and current_turf_name == turf_name then
                _send_system_priority_command("/capturf")
            end
        end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            return color == Colors.NEWS and text == "Turf Info:"
        end,
        function()
            return is_command_self_sent("turfinfo")
        end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            if color == Colors.WHITE then
                local turf_name, captured_by, time_left = text:match(
                    "^%* (.-) | Capper: .- | .-: (.-) | Time left: (.-)$")

                if turf_name and captured_by and time_left then
                    if _turfs[turf_name] then
                        return { turf_name, captured_by, time_left }
                    end
                end
            end
            return false
        end,
        function(turf_name, captured_by, time_left)
            if time_left == "Less than 1 minute" then
                time_left = 1
            else
                time_left = tonumber(time_left:match("(%d+)")) or 0
            end

            _start_turf_war(turf_name, captured_by, time_left)

            return is_command_self_sent("turfinfo")
        end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            if color == Colors.YELLOW then
                local turf_name, captured_by = text:match(
                    "^.- is attempting to take control of (.-) for (.-) %(15 minutes remaining%)%.$")

                if turf_name and captured_by then
                    if _turfs[turf_name] then
                        return { turf_name, captured_by }
                    end
                end
            end
            return false
        end,
        function(turf_name, captured_by)
            _start_turf_war(turf_name, captured_by, 15)
        end
    )

    shared.event_handler:register(
        "GANG_ZONE_FLASH",
        function(zoneid, color)
            return zoneid >= 0 and zoneid <= 33
        end,
        function()
            if _active_turf_war.refresh_timer:is_paused() then
                lua_thread.create(function()
                    wait(0)
                    samp_send_hidden_command("turfinfo")
                end)
            end
        end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            if color == Colors.YELLOW then
                local turf, captured_by = text:match("^.- has taken control of (.-) for (.-)%.$")
                if turf and captured_by and _turfs[turf] then
                    return { turf, captured_by }
                end
            end
            return false
        end,
        function(turf, captured_by)
            _turfs[turf].owner = captured_by
            _turfs[turf].hours = 73
            _turfs[turf].known = true

            _end_turf_war()
            require('src.core.CaptureRequests').after_capture()
        end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            return color == Colors.GRAD2 and not _active_turf_war.refresh_timer:is_paused() and text == "Nobody is attempting to capture any turfs or no turfs are available for capture yet."
        end,
        function()
            _end_turf_war()

            return is_command_self_sent("turfinfo")
        end
    )

    shared.event_handler:register(
        "SERVER_MESSAGE",
        function(color, text)
            return color == Colors.WHITE and text:match("^The time is now %d+:00+%.$")
        end,
        function()
            for _, turf in pairs(_turfs) do
                if turf.hours > 0 then
                    turf.hours = turf.hours - 1
                end
            end
        end
    )

    shared.event_handler:register(
        "PED_TICK",
        function(x, y, z)
            if _config.spam_capture[0] and spam_capture_timer:is_ready() and not Player:is_on_admin_duty() then
                return { x, y, z }
            end
            return false
        end,
        function(x, y, z)
            local turf_name = Turfs:get_current_turf(x, y)

            if turf_name and _turfs[turf_name].hours <= 1 then
                spam_capture_timer:trigger()
                _send_system_priority_command("/capturf")
            end
        end
    )
end

local function _register_commands()
    sampRegisterChatCommand(
        "acapt",
        function()
            _config.auto_capture[0] = not _config.auto_capture[0]
            msg(string.format("Auto Cap Turf has been %s{FFFFFF}.",
                _config.auto_capture[0] and "{6DFB6D}enabled" or "{FF0000}disabled"))
        end
    )

    sampRegisterChatCommand(
        "spamt",
        function(args)
            if args~='' then
                local interval=tonumber(args)
                if not interval or interval<1 or interval>3600 then return msg('USAGE: /spamt [1-3600 seconds]') end
                _config.spam_interval[0]=interval
                return msg(string.format('Spam Cap Turf delay set to {6DFB6D}%g s',interval))
            end
            _config.spam_capture[0] = not _config.spam_capture[0]
            if _config.spam_capture[0] then
                msg(string.format('Spam Cap Turf is {6DFB6D}enabled{FFFFFF}, {6DFB6D}%gs{FFFFFF} delay. {6DFB6D}/spamt amount to edit delay',_config.spam_interval[0]))
            else msg('Spam Cap Turf has been {FF0000}disabled') end
        end
    )

    sampRegisterChatCommand("findturf", function(args)
        local active = _active_turf_war
        local name = not active.refresh_timer:is_paused() and active.name or Turfs:get_next_turf()
        local query = Rules.trim(args or ""):lower()
        -- Keep the previous named lookup for players who use it.
        if query ~= "" then
            name = nil
            for key in pairs(_turfs) do
                if key:lower() == query then name = key; break end
                if key:lower():find(query, 1, true) and (not name or key < name) then name = key end
            end
        end
        local turf = _turfs[name]
        if not turf then
            if query ~= "" then return msg("Turf not found.") end
            return msg("No current or upcoming turf information yet.")
        end
        placeWaypoint((turf.min_x + turf.max_x) / 2, (turf.min_y + turf.max_y) / 2, 5)
        local status
        if name == active.name and not active.refresh_timer:is_paused() then
            status = "Being captured by " .. Rules.strip(active.captured_by)
        elseif turf.hours > 0 then
            status = "Available in " .. Rules.capture_time(turf.hours)
        elseif turf.known then
            status = "Currently available"
        end
        msg("Waypoint placed at " .. name .. (status and " | " .. status or "") .. ".")
    end)
end

function Turfs:get_active_turf()
    return _active_turf_war
end

function Turfs:get_current_turf(x, y)
    for name, turf in pairs(_turfs) do
        if x >= turf.min_x and x <= turf.max_x and y >= turf.max_y and y <= turf.min_y then
            return name
        end
    end
    return nil
end

function Turfs:get_next_turf()
    return Rules.next_capture(_turfs, _active_turf_war.name, 73)
end

function Turfs:get_turf_data(name)
    return _turfs[name]
end

function Turfs:get_all_turfs()
    return _turfs
end

function Turfs:update_snapshot()
    return require('src.core.UpdateHandoff').snapshot(_turfs,_active_turf_war)
end

function Turfs:register()
    carboneum.load(CONFIG_PATH, _config)
    _config.overlay.display_inside_interiors=nil
    -- Automatic captures require a fresh opt-in after each script load.
    _config.auto_capture[0] = false

    local last_hint = {}
    shared.event_handler:register("SERVER_CONNECTED", function() return true end, function()
        last_hint = {}
        _end_turf_war()
        for _, row in pairs(_turfs) do
            row.owner, row.hours, row.known = "{2641FE}Neutral", 0, nil
        end
    end)
    -- Queue the tip one frame later so the original server line appears above it.
    shared.event_handler:register("SERVER_MESSAGE", function(color, text)
        if color ~= Colors.YELLOW then return false end
        local plain = Rules.strip(text)
        local name = plain:match("^(.-) has become available for capture%.$")
        local attempt = plain:match("^.- is attempting to take control of (.-) for .- %(%d+ minutes? remaining%)%.$")
        if _turfs[name or attempt] then return { name or attempt, name ~= nil } end
    end, function(name, available)
        if available then _turfs[name].known, _turfs[name].hours = true, 0 end
        local now = os.clock()
        if last_hint[name] and now - last_hint[name] < 5 then return end
        last_hint[name] = now
        lua_thread.create(function()
            wait(0)
            if last_hint[name] == now then msg("Use /findturf to locate the turf") end
        end)
    end)
    _register_event_handlers()
    _register_commands()

    _active_turf_war.refresh_timer:pause()
    local state=shared.update_session
    if not (state and require('src.core.UpdateHandoff').restore(state.turfs,_turfs,false,_start_turf_war)) then
        samp_send_hidden_command("turfs")
    end


end

function Turfs:get_config()
    return _config
end

function Turfs:get_overlay_config()
    return _config.overlay
end

function Turfs:save_config()
    return carboneum.save(CONFIG_PATH, _config)
end

function Turfs:render_ui_settings()
    imgui.DrawChild("Turfs", function(width)
        imgui.Text("Show upcoming turf war info")
        imgui.SameLine(width - imgui.ToggleButtonWidth())
        imgui.ToggleButton("##turfs_overlay_upcoming_war", _config.overlay.display_next_information)

        imgui.Separator()

        imgui.Text("Show active turf war info")
        imgui.SameLine(width - imgui.ToggleButtonWidth())
        imgui.ToggleButton("##turfs_overlay_active_war", _config.overlay.display_war_information)

        imgui.Separator()
        imgui.Text("Automatically capture turfs as soon as they become available - /acapt")
        imgui.SameLine(width - imgui.ToggleButtonWidth())
        imgui.ToggleButton("##turfs_auto_capture", _config.auto_capture)

        imgui.Separator()

        imgui.Text("Run capture command periodically - /spamt")
        imgui.SameLine(width - imgui.ToggleButtonWidth())
        imgui.ToggleButton("##turfs_spam_capture", _config.spam_capture)

        if _config.spam_capture[0] then
            imgui.Separator()

            imgui.Text("Capture spam interval")
            imgui.SameLine(width - 40)
            imgui.SetNextItemWidth(40)
            imgui.DragFloat("##turfs_spam_interval", _config.spam_interval, 1, 1, 10.0, "%.1fs")
        end
    end)


end

return Turfs

end

package.preload['src.components.Vehicles'] = function()
-- Scoped dialog automation for storage, tow and GPS; row numbers are one-based.
local shared=require('src.shared')
local R=require('src.core.Rules')
local Config=require('src.core.Config')
local MainWindow=require('src.ui.MainWindow')
local V={}
local cache_file='config/Leone Menu/vehicle-storage.json'
local cache={}
local pending
local spawned_at, startup_requested, refresh_at
local visible_storage
local changes={}
local font, font_size

local function identity()
    if not sampIsLocalPlayerSpawned or not sampIsLocalPlayerSpawned()
        or not sampGetCurrentServerAddress then return end
    local ok,id=sampGetPlayerIdByCharHandle(PLAYER_PED)
    local host,port=sampGetCurrentServerAddress()
    local name=ok and sampGetPlayerNickname(id)
    if name and host and port then return host..':'..port..'/'..name end
end

local function storage_row(row)
    if row then return row:match('^Vehicle:%s*(.-)%s*|%s*Status:%s*(%a+)') end
end

local function cache_storage(rows)
    local key=identity()
    if not key then return end
    local vehicles={}
    for slot,row in ipairs(rows) do
        local name,status=storage_row(row)
        if name and name~='' and (status=='Stored' or status=='Spawned') then
            vehicles[#vehicles+1]={slot=slot,name=name,spawned=status=='Spawned'}
        elseif row~='' and row:lower()~='empty' then
            return -- Keep the previous list if the server layout changed.
        end
    end
    if #rows==0 then return end
    cache[key]=vehicles
    Config.save(cache_file,cache)
    return true
end

local function prune_changes(key,now)
    for i=#changes,1,-1 do
        local change=changes[i]
        if change.key~=key or now>change.expires then table.remove(changes,i) end
    end
end

local function track_change(rows,slot)
    local key=identity()
    if not key then return end
    local now=getGameTimer()
    refresh_at=now+500
    prune_changes(key,now)
    local name,status=storage_row(rows[slot])
    if name and (status=='Stored' or status=='Spawned') then
        changes[#changes+1]={key=key,slot=slot,name=name,spawned=status=='Stored',expires=now+6000}
    end
end

local function confirm_change(name,spawned)
    local key=identity()
    if not key then return end
    prune_changes(key,getGameTimer())
    for i,change in ipairs(changes) do
        if change.name==name and change.spawned==spawned then
            table.remove(changes,i)
            local vehicles=cache[key]
            if type(vehicles)~='table' then return end
            for _,vehicle in ipairs(vehicles) do
                if type(vehicle)=='table' and vehicle.slot==change.slot and vehicle.name==name then
                    if vehicle.spawned~=spawned then
                        vehicle.spawned=spawned
                        Config.save(cache_file,cache)
                    end
                    if #changes==0 then refresh_at=nil end
                    return
                end
            end
            return
        end
    end
end

local function release_font()
    if font then renderReleaseFont(font);font=nil end
end

local function draw_preview()
    if not sampIsChatInputActive() or sampIsDialogActive() or not pass_render_checks()
        then return end
    local command,args=R.trim(sampGetChatInputText() or ''):lower():match('^/(%a+)(.*)$')
    if command~='vst' and command~='fv' and command~='vtow' then return end
    if args~='' and not args:match('^%s+%d+$') then return end
    local key=identity()
    local vehicles=key and cache[key]
    if type(vehicles)~='table' or #vehicles==0 then return end
    local width,height=getScreenResolution()
    local old_size=math.max(10,math.min(20,math.floor(height/90+0.5)))
    local compact_size=math.floor(old_size*0.35+0.5)
    -- MoonLoader creates fonts at whole-pixel heights.
    local size=math.floor(compact_size*1.35*1.05+0.5)
    if font_size~=size or not font then
        release_font()
        font=renderCreateFont('Arial',size,5)
        font_size=size
    end
    if not font then return end
    local gap=math.max(32,math.floor(height*0.055))
    local y=height*0.36
    -- WindowBottom is the last rendered chat row. Leave room for the input box
    -- below it as well as a visible gap, even with a one-line chat window.
    local chat=sampGetChatInfoPtr and sampGetChatInfoPtr()
    local page_size=chat and chat>0 and readMemory(chat,4,false)
    if page_size and page_size>=1 and page_size<=100
        and readMemory(chat+8,4,false)==sampGetChatDisplayMode() then
        local bottom=readMemory(chat+0x12E,4,false)
        if bottom and bottom>0 and bottom<=height then
            y=math.max(math.floor(height*0.11),bottom+gap)
        end
    end
    local x=math.floor(math.max(10,width*0.012))
    local step=renderGetFontDrawHeight(font)+1
    for _,vehicle in ipairs(vehicles) do
        if y+step>height then break end
        if type(vehicle)=='table' and type(vehicle.slot)=='number' and vehicle.slot%1==0
            and vehicle.slot>=1 and vehicle.slot<=50 and type(vehicle.name)=='string'
            and #vehicle.name<=80 and not vehicle.name:find('[%c{}]') then
            local prefix=('%d. '):format(vehicle.slot)
            if vehicle.spawned==true then
                renderFontDrawText(font,prefix,x,y,0xFFFFFFFF)
                renderFontDrawText(font,vehicle.name,x+renderGetFontDrawTextLength(font,prefix),y,0xFF00FF00)
            else
                renderFontDrawText(font,prefix..vehicle.name,x,y,0xFFFFFFFF)
            end
            y=y+step
        end
    end
end
local function stop(text,id,index)
    pending=nil
    if id then sampSendDialogResponse(id,0,index or 0,'') end
    if text then msg(text) end
end
local function query()
    if not pending then return end
    pending.deadline=os.clock()+6
    samp_send_hidden_command(pending.kind=='find' and 'trackcar' or 'vst')
end
function V.rows(text,style)
    local rows={}
    for row in (text..'\n'):gmatch('(.-)\n')do
        local plain=R.trim(R.strip(row))
        rows[#rows+1]=plain
    end
    if style==5 then table.remove(rows,1)end
    while rows[#rows]=='' do table.remove(rows) end
    return rows
end
local function begin(kind,args)
    args=R.trim(args)
    if kind=='toggle' and args=='' then
        if pending and pending.kind=='cache' then
            pending=nil -- The startup reply can now serve the user's visible /vst.
        else
            pending=nil
            samp_send_hidden_command('vst')
        end
        return
    end
    local slot=tonumber(args)
    if not slot or slot%1~=0 or slot<1 or slot>50 then return msg('USAGE: /'..({toggle='vst',tow='vtow',find='fv'})[kind]..' [Slot Number]')end
    local reuse=pending and pending.kind=='cache' and kind~='find'
    if pending and not reuse then return msg('Please wait for the current vehicle request.')end
    local deadline=reuse and pending.deadline
    pending={kind=kind,slot=slot,stage='initial',polls=0,deadline=deadline}
    if not reuse then query() end
end
function V:startup_state()
    return {requested=startup_requested==true,spawned_at=spawned_at}
end
function V:register()
    local state=shared.update_session and shared.update_session.vehicle
    if type(state)=='table' then
        startup_requested=state.requested==true
        if type(state.spawned_at)=='number' then spawned_at=state.spawned_at end
    end
    local saved=Config.read(cache_file)
    if saved then
        local decoded=require('dkjson').decode(saved)
        if type(decoded)=='table' then cache=decoded end
    end
    addEventHandler('onScriptTerminate',function(script)
        if script==thisScript() then release_font() end
    end)
    shared.event_handler:register('PED_TICK',function()
        return (not startup_requested or refresh_at~=nil) and identity()~=nil
    end,function()
        local now=getGameTimer()
        spawned_at=spawned_at or now
        local due=not startup_requested and now-spawned_at>=11000 or refresh_at and now>=refresh_at
        if due and not pending and not sampIsDialogActive()
            and not sampIsChatInputActive() and not MainWindow:is_open() and not is_cursor_active() then
            startup_requested=true
            refresh_at=nil
            pending={kind='cache'}
            query()
        end
    end)
    shared.event_handler:register('PED_TICK',function() return next(cache)~=nil end,draw_preview)
    sampRegisterChatCommand('vst',function(args)begin('toggle',args)end)
    sampRegisterChatCommand('vtow',function(args)begin('tow',args)end)
    sampRegisterChatCommand('fv',function(args)begin('find',args)end)
    shared.event_handler:register('SHOW_DIALOG',function(id,style,title,b1,b2,text)
        visible_storage=nil
        if not (style==2 or style==4 or style==5)then return false end
        title=R.trim(R.strip(title))
        if pending and pending.kind=='find' and title=='Vehicle GPS Tracking' then return {id,style,text}end
        if title:match('^Vehicle storage %(empty slots available: %d+%)$')then return {id,style,text,true}end
        return false
    end,function(id,style,text,is_storage)
        local p=pending
        -- /trackcar uses listitem directly. Storage parsing can mistake a leading
        -- blank line for slot 1. Let the server decide if this GPS slot is trackable.
        if p and p.kind=='find' and not is_storage then
            pending=nil
            sampSendDialogResponse(id,1,p.slot-1,'')
            return false
        end
        local rows=V.rows(text,style)
        if p and p.kind=='cache' then
            stop(nil,id,0)
            -- A completed reconciliation supersedes earlier unconfirmed changes.
            if cache_storage(rows) then changes={} end
            return false
        end
        if is_storage then cache_storage(rows) end
        if not p or (is_storage and p.kind=='find') then
            if is_storage then visible_storage={id=id,rows=rows} end
            return
        end
        local row=rows[p.slot];local index=p.slot-1
        if not row or row=='' or row:lower()=='empty' then stop('That vehicle slot is empty or unavailable.',id,index);return false end
        if p.kind=='toggle' then
            track_change(rows,p.slot)
            pending=nil;sampSendDialogResponse(id,1,index,'');return false
        end
        local name,status=storage_row(row)
        if not name or (status~='Spawned' and status~='Stored') then stop('Vehicle list changed; stopped the tow.',id,index);return false end
        if p.stage=='initial' then
            if status=='Stored' then stop("The vehicle you tried towing isn't spawned in, stopped the tow.",id,index);return false end
            p.name=name;p.stage='wait_stored';p.deadline=os.clock()+6
            track_change(rows,p.slot)
            sampSendDialogResponse(id,1,index,'')
            lua_thread.create(function()wait(400);if pending==p then query()end end)
        elseif name~=p.name then stop('Vehicle slot changed; stopped the tow.',id,index)
        elseif status=='Stored' then
            track_change(rows,p.slot)
            pending=nil;sampSendDialogResponse(id,1,index,'')
        else
            p.polls=p.polls+1
            sampSendDialogResponse(id,0,index,'')
            if p.polls>=2 then stop('The vehicle was not stored by the server; stopped the tow.')
            else lua_thread.create(function()wait(500);if pending==p then query()end end)end
        end
        return false
    end)
    shared.event_handler:register('SEND_DIALOG_RESPONSE',function(id)
        return visible_storage and id==visible_storage.id
    end,function(_,button,index)
        local rows=visible_storage.rows
        visible_storage=nil
        if button==1 and type(index)=='number' then track_change(rows,index+1) end
    end)
    shared.event_handler:register('SERVER_MESSAGE',function(_,text)
        local plain=R.strip(text)
        local name=plain:match('^You have stored your (.-)%. The vehicle has been despawned%.$')
        if name then return {name,false} end
        name=plain:match('^You have taken your (.-) out of storage%. The vehicle has been spawned at the last parking location%.$')
        if name then return {name,true} end
        return false
    end,confirm_change)
    shared.event_handler:register('PED_TICK',function()return pending and os.clock()>pending.deadline end,function()stop(pending.kind~='cache' and 'Vehicle request timed out; stopped.' or nil)end)
end
return V

end

package.preload['src.components.VestSkinFeed'] = function()
local Http=require('src.utils.AsyncHttpRequest')
local R=require('src.core.Rules')
local Feed={}
Feed.__index=Feed

function Feed.new()
    return setmetatable({url='',skins={}},Feed)
end

function Feed:set_url(value)
    local url=R.trim(value)
    if self.url==url then return end
    self.url=url
    self.skins={}
    self.next_check=os.clock()+0.7
    self.status=url~='' and 'Waiting to load skin IDs...' or nil
end

function Feed:tick(active)
    if self.request and self.request:poll() then self.request=nil end
    if not active or self.request or self.url=='' or not self.next_check or os.clock()<self.next_check then return end

    local url=self.url
    local target=url:gsub('#.*$','')
    local host,path=target:match('^https://([%w.%-]+)(.*)$')
    if not host or (path~='' and path:sub(1,1)~='/') or target:find('[%s%c]') then
        self.status='Enter an HTTPS URL for a skin list.'
        self.next_check=nil
        return
    end

    self.next_check=os.clock()+3600
    self.status='Loading skin IDs...'
    local function failed(status)
        if self.url~=url then return end
        self.status=status..(next(self.skins) and ' Keeping the last list from this URL.' or '')
        self.next_check=os.clock()+60
    end
    local ok,request=pcall(function()
        return Http:new('GET',path=='' and target..'/' or target,nil,20,true):then_(function(response)
            if self.url~=url then return end
            if response.status_code~=200 then return failed('Could not load the skin URL.') end
            local ids=R.html_skins(response.text)
            if not ids then return failed('No valid skin ID list was found.') end
            local skins={}
            for _,id in ipairs(ids) do skins[id]=true end
            self.skins=skins
            self.status=('%d skin IDs loaded.'):format(#ids)
        end):catch(function() failed('Could not load the skin URL.') end)
    end)
    if ok then self.request=request else failed('Could not load the skin URL.') end
end

return Feed

end

package.preload['src.components.WeaponOffers'] = function()
local imgui = require('upmimgui')
local H = require('src.ui.Helpers')
local Rules = require('src.core.Rules')
local shared = require('src.shared')

local W = {}
local cfg, save

-- MoonLoader slots are one-based. Melee, gifts and brass knuckles share a
-- single ranking here, even though GTA stores them in different slots.
local groups = {
    {slots = {3}, weapons = {{'9mm', 22}, {'sdpistol', 23}, {'deagle', 24}}},
    {slots = {4}, weapons = {{'shotgun', 25}, {'spas12', 27}}},
    {slots = {5}, weapons = {{'tec9', 32}, {'uzi', 28}, {'mp5', 29}}},
    {slots = {6}, weapons = {{'ak47', 30}, {'m4', 31}}},
    {slots = {7}, weapons = {{'rifle', 33}, {'sniper', 34}}},
    {slots = {1, 2, 11}, weapons = {
        {'flowers', 14, 1}, {'cane', 15, 1}, {'shovel', 6, 1}, {'poolcue', 7, 1},
        {'golfclub', 2, 1}, {'dildo', 10, 1, 11}, {'katana', 8, 1},
        {'knuckles', 1, 2}, {'baseballbat', 5, 3},
    }},
}
local by_name = {}
local weapon_names = {}
-- Camera and parachute can be dropped, but cannot be crafted.
local drop_by_id = {[43]='camera', [46]='parachute'}
for _, group in ipairs(groups) do
    group.ranks = {}
    for index, weapon in ipairs(group.weapons) do
        local name, id, tier, alternate = unpack(weapon)
        local rank = tier or index
        by_name[name] = {group = group, rank = rank}
        drop_by_id[id] = name
        if alternate then drop_by_id[alternate] = name end
        weapon_names[#weapon_names+1]=name
        group.ranks[id] = rank
        if alternate then group.ranks[alternate] = rank end
    end
end

function W.drop_held(args)
    if Rules.trim(args or '')~='' then return msg('Usage: /dw') end
    if sampGetGamestate()~=3 or not sampIsLocalPlayerSpawned() or not doesCharExist(PLAYER_PED) then
        return msg('Spawn first to drop a weapon.')
    end
    local id=getCurrentCharWeapon(PLAYER_PED)
    if id==0 then return msg('You are not holding a weapon.') end
    local name=drop_by_id[id]
    if not name then return msg('This weapon cannot be dropped with /dropweapon.') end
    sampSendChat('/dropweapon '..name)
end

local drop_names={'sdpistol','9mm','shotgun','mp5','uzi','tec9','rifle','m4','ak47'}
local aliases={['colt45']='9mm', ['silencedpistol']='sdpistol', ['silencepistol']='sdpistol',
    ['countyrifle']='rifle', ['countryrifle']='rifle', ['combatshotgun']='spas12', ['sniperrifle']='sniper',
    ['deserteagle']='deagle'}

local function weapon_name(text)
    local key=Rules.trim(text):lower():gsub('[%s%-]','')
    return aliases[key] or (by_name[key] and key)
end

function W.defaults()
    return {binds = {}, next_id = 1, auto_accept = imgui.new.bool(false)}
end

local function bind_name(row)
    return 'sell_weapon_' .. row.id
end

local function register_bind(row)
    local function sell()
        local weapon = weapon_name(row.weapon)
        if not weapon then return end
        if row.self_craft then
            sampSendChat('/makegun '..weapon)
            return
        end

        local aimed, ped = getCharPlayerIsTargeting(PLAYER_HANDLE)
        if not aimed or ped == PLAYER_PED or not doesCharExist(ped) then return end
        local found, id = sampGetPlayerIdByCharHandle(ped)
        if found and sampIsPlayerConnected(id) then
            sampSendChat(('/sellgun %d %s 0'):format(id, weapon))
        end
    end

    local hotkeys = shared.hotkey_manager
    local name = bind_name(row)
    if not hotkeys:register(name, row.keys, sell) then
        row.keys = {}
        hotkeys:register(name, row.keys, sell)
    end
end

local function add_bind(self_craft)
    local row = {id = cfg.next_id, weapon = '', keys = {}, self_craft = self_craft}
    cfg.next_id = row.id + 1
    table.insert(cfg.binds, row)
    register_bind(row)
end

local function accept_offer(_, text)
    local name, price = Rules.strip(text):match(
        '^%* Arms Dealer .- wants to sell you an? (.-) for %$(%d+), %(type /accept weapon%) to buy%.$')
    if not name or tonumber(price) > 1 or not doesCharExist(PLAYER_PED) then return end
    local offer = by_name[Rules.trim(name):lower()]
    if not offer then return end

    for _, slot in ipairs(offer.group.slots) do
        local owned = getCharWeaponInSlot(PLAYER_PED, slot)
        local rank = offer.group.ranks[owned]
        if owned ~= 0 and (not rank or rank >= offer.rank) then return end
    end
    sampSendChat('/accept weapon')
end

function W:register(config, on_save)
    cfg, save = config, on_save
    for _, row in ipairs(cfg.binds) do
        row.weapon=weapon_name(row.weapon) or row.weapon
        register_bind(row)
        cfg.next_id = math.max(cfg.next_id, row.id + 1)
    end
    if #cfg.binds == 0 then add_bind() end
    shared.event_handler:register('SERVER_MESSAGE', function() return cfg.auto_accept[0] end, accept_offer)
end

local function weapon_label(name)
    return (name=='uzi' or name=='tec9') and (name..' - Sapphire+') or name
end

local function weapon_selector(row, width, craft_color)
    local selected=weapon_name(row.weapon)
    if row.self_craft then
        imgui.PushStyleColor(imgui.Col.FrameBg,craft_color)
        imgui.PushStyleColor(imgui.Col.FrameBgHovered,craft_color)
        imgui.PushStyleColor(imgui.Col.PopupBg,craft_color)
    end
    imgui.SetNextItemWidth(width)
    if imgui.BeginCombo('##weapon_name',selected and weapon_label(selected) or 'Select a weapon') then
        for _,name in ipairs(weapon_names) do
            local sapphire=name=='uzi' or name=='tec9'
            if sapphire then imgui.PushStyleColor(imgui.Col.Text,imgui.ImVec4(183/255,209/255,235/255,1)) end
            if imgui.Selectable(weapon_label(name),name==selected) then
                row.weapon=name
                save()
            end
            if sapphire then imgui.PopStyleColor() end
            if name==selected then imgui.SetItemDefaultFocus() end
        end
        imgui.EndCombo()
    end
    if row.self_craft then imgui.PopStyleColor(3) end
end

function W.drop_defaults()
    local choices={}
    for _,name in ipairs(drop_names) do choices[name]=imgui.new.bool(false) end
    return {enabled=imgui.new.bool(false),choices=choices}
end

function W.register_paycheck_drop(config)
    local pending={}
    shared.event_handler:register('SERVER_CONNECTED',function()return true end,function() pending={} end)
    shared.event_handler:register('SERVER_MESSAGE',function()return config.enabled[0] end,function(_,text)
        local tier,gift=Rules.trim(Rules.strip(text)):lower():match('^(%a+) donator gift:%s*(.+)$')
        if tier~='diamond' and tier~='sapphire' and tier~='ruby' then return end
        local name=weapon_name(gift)
        if name and config.choices[name] and config.choices[name][0] and not pending[name] then
            local current=pending
            current[name]=true
            lua_thread.create(function()
                wait(100) -- Let SA-MP apply the paycheck's weapon grant before sending the command.
                if current~=pending then return end
                pending[name]=nil
                if config.enabled[0] and config.choices[name][0] and sampGetGamestate()==3 and sampIsLocalPlayerSpawned() then
                    sampSendChat('/dropgun '..name)
                end
            end)
        end
    end)
end

function W.render_paycheck_drop(config,on_save)
    imgui.DrawChild('Paycheck Weapons',function(width)
        imgui.Text('Automatically drop bad weapons on paycheck')
        local toggle_width=imgui.ToggleButtonWidth()
        if config.enabled[0] then
            imgui.SameLine(width-toggle_width-86-imgui.GetStyle().ItemSpacing.x)
            local opened=imgui.AnimButton('Config##paycheck_weapons',imgui.ImVec2(86,0))
            local anchor=imgui.GetItemRectMin()
            if imgui.IsItemHovered() then imgui.SetTooltip('The weapons you tick here will be dropped on a paycheck.') end
            if opened then imgui.OpenPopup('paycheck_weapon_choices') end
            imgui.SetNextWindowPos(anchor,imgui.Cond.Appearing,imgui.ImVec2(0,1))
            if imgui.BeginPopup('paycheck_weapon_choices') then
                for _,name in ipairs(drop_names) do
                    if imgui.Checkbox(name,config.choices[name]) then on_save() end
                end
                imgui.EndPopup()
            end
        end
        imgui.SameLine(width-toggle_width)
        if imgui.ToggleButton('##paycheck_drop',config.enabled) then on_save() end
    end)
end

function W:render_ui_settings()
    imgui.DrawChild('Weapons', function(width)
        imgui.TextWrapped('Select a weapon and assign a keybind. Aim at a player to sell for $0, or add a self-craft bind to use /makegun.')
        local height = imgui.GetFrameHeight()
        local button = imgui.ImVec2(height, 0)
        local key_size = imgui.ImVec2(180, 0)
        local field_width = math.max(70,math.min(350, width - key_size.x - 2 * height - 3 * imgui.GetStyle().ItemSpacing.x))
        local craft_color=imgui.ImVec4(0.26,0.20,0.36,1)
        local add, remove
        for i, row in ipairs(cfg.binds) do
            imgui.PushID(row.id)
            weapon_selector(row,field_width,craft_color)
            imgui.SameLine()
            local keys = shared.hotkey_manager:draw_key_editor(bind_name(row), key_size)
            if keys then row.keys = keys; save() end
            imgui.SameLine()
            if i == 1 then
                if imgui.AnimButton('+##weapon_add', button) then add='sell' end
                if imgui.IsItemHovered() then imgui.SetTooltip('click this to add a new weapon to sell to someone else') end
                imgui.SameLine()
                imgui.PushStyleColor(imgui.Col.Button,craft_color)
                if imgui.AnimButton('+##weapon_craft_add', button) then add='craft' end
                imgui.PopStyleColor()
                if imgui.IsItemHovered() then imgui.SetTooltip('click this to add a new weapon that you sell to yourself') end
            elseif imgui.AnimButton('-##weapon_remove', button) then
                remove = i
            end
            imgui.PopID()
        end
        if add then add_bind(add=='craft'); save() end
        if remove then
            local row = table.remove(cfg.binds, remove)
            shared.hotkey_manager:unregister(bind_name(row))
            save()
        end
        imgui.Separator()
        local tip = "Only accepts if the weapon offered is better than yours, or you don't currently have that weapon on you"
        if H.toggle('Auto accept weapons if offered at 1$ or 0$', 'weapon_auto_accept', cfg.auto_accept, width, tip) then
            save()
        end
        if imgui.IsItemHovered() then imgui.SetTooltip(tip) end
    end)
end

return W

end

package.preload['src.core.AllianceRoster'] = function()
return {
    {short='HCC', name='Hollow Carnival Circle', color=0xFDB3FF},
    {short='GSH', name='Grove Street Hustlas', color=0x0D660B},
    {short='HOM', name='House of Mercy', color=0xFFFFC1},
    {short='Leone', name='Leone', color=0x2B4866},
}

end

package.preload['src.core.CaptureRequests'] = function()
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

end

package.preload['src.core.Colors'] = function()
-- Module: F:\2025\EDrive\dev\luapack\src\core\Colors.lua

local function to_signed(hex)
    if hex >= 0x80000000 then
        return hex - 0x100000000
    end
    return hex
end

local Colors          = {}

Colors.ALLDEPT        = to_signed(0xFF8282AA)
Colors.DBLUE          = to_signed(0x2641FEAA)
Colors.TEAM_BLUE      = to_signed(0x2641FE00)
Colors.TEAM_MED_COLOR = to_signed(0xFF828200)
Colors.DEPTRADIO      = to_signed(0xFFD7004A)
Colors.RADIO          = to_signed(0x8D8DFFFF)
Colors.FREQUENCY      = to_signed(0x6DFB6DFF)
Colors.NEWS           = to_signed(0xFFA500AA)

Colors.WHITE          = to_signed(0xFFFFFFAA)
Colors.GREY           = to_signed(0xAFAFAFAA)
Colors.GRAD1          = to_signed(0xB4B5B7FF)
Colors.GRAD2          = to_signed(0xBFC0C2FF)
Colors.ORANGE         = to_signed(0xFF8000FF)
Colors.LIGHTBLUE      = to_signed(0x33CCFFAA)
Colors.YELLOW         = to_signed(0xFFFF00AA)
Colors.YELLOW2        = to_signed(0xE8E82EFF)
Colors.LIGHTRED       = to_signed(0xFF6347AA)
Colors.GREEN          = to_signed(0x049C71AA)

return Colors

end

package.preload['src.core.Config'] = function()
-- Leone persistence; preserves Sputnik's table/cdata settings API.
local ffi = require('ffi')
local json = require('dkjson')
local Config = {}
local function encode_value(v)
    if type(v) == 'cdata' then
        local n = assert(tonumber(tostring(ffi.typeof(v)):match('%[(%d+)%]')), 'Unsupported config cdata')
        local a = {}
        for i=0,n-1 do
            if type(v[i])=='boolean' then a[i+1]=v[i] else a[i+1]=tonumber(v[i]) end
        end
        return {__array=a}
    elseif type(v) == 'table' then
        local out = {}
        for k,x in pairs(v) do out[k] = encode_value(x) end
        return out
    end
    return v
end
local function merge(target, data)
    for source_key,v in pairs(data) do
        local k=source_key
        if type(k)=='string' and tonumber(k) and target[tonumber(k)]~=nil then k=tonumber(k) end
        local old = target[k]
        if type(old) == 'cdata' and type(v) == 'table' and type(v.__array) == 'table' then
            local n = assert(tonumber(tostring(ffi.typeof(old)):match('%[(%d+)%]')), 'Unsupported config cdata')
            for i=0,n-1 do
                local x=v.__array[i+1]
                -- Older builds lost false bools and saved an empty __array.
                if x==nil and type(old[i])=='boolean' then old[i]=false
                elseif type(x)==type(old[i]) then old[i]=x end
            end
        elseif type(old)=='table' and type(v)=='table' and not v.__array then merge(old,v)
        elseif old==nil or type(old)==type(v) then target[k]=v end
    end
end
local Files=require('src.utils.UpdateFiles')
Config.path=Files.path
Config.read=Files.read
Config.write=Files.write

function Config.save(path, settings)
    local ok,data=pcall(function() return json.encode(encode_value(settings),{indent=true}) end)
    if not ok then return false,data end
    local old=Config.read(path)
    if old==data then return true end
    if old and type(json.decode(old))=='table' then Config.write(path..'.bak',old) end
    local success,err=Config.write(path,data)
    if not success then print('[Leone Menu] Config save failed: '..tostring(err)) end
    return success,err
end
function Config.load(path, settings)
    local data=Config.read(path)
    if not data then return Config.save(path,settings) end
    local parsed,_,err=json.decode(data)
    if type(parsed)~='table' or err then
        print('[Leone Menu] Invalid config; trying backup: '..path)
        parsed=json.decode(Config.read(path..'.bak') or '')
    end
    if type(parsed)=='table' then merge(settings,parsed) end
    return true
end
return Config

end

package.preload['src.core.CustomLocations'] = function()
local Rules = require('src.core.Rules')

local locations = {
    {name="All Saints Hospital",min_x=1133.3644,max_x=1199.4504,min_y=-1400.8804,max_y=-1273.7079,point=false},
    {name="County General Hospital",min_x=1981.6985,max_x=2112.8921,min_y=-1473.1101,max_y=-1341.7203,point=false},
    {name="Maximus Club",min_x=1813.8079,max_x=1944.1582,min_y=-1760.2096,max_y=-1606.4039,point=false},
    {name="Pizza Stacks",min_x=2098.3291,max_x=2134.1362,min_y=-1831.5007,max_y=-1759.5227,point=false},
    {name="Downtown LS Bank",min_x=1371.334,max_x=1531.8296,min_y=-1039.7273,max_y=-933.7825,point=false},
    {name="Rodeo Bank",min_x=500.8312,max_x=633.2853,min_y=-1358.8105,max_y=-1201.9067,point=false},
    {name="Dice Casino",min_x=747.7726,max_x=788.3983,min_y=-1595.5197,max_y=-1516.7189,point=false},
    {name="Star Tower",min_x=1499.6473,max_x=1596.3043,min_y=-1402.3785,max_y=-1302.6461,point=false},
    {name="East Beach Stadium",min_x=2635.2527,max_x=2844.8594,min_y=-1898.3109,max_y=-1647.9591,point=false},
    {name="Glen Park BM",min_x=1961.808,max_x=2080.8647,min_y=-1321.8481,max_y=-1253.4957,point=false},
    {name="LSPD HQ",min_x=1522.7148,max_x=1612.5985,min_y=-1739.2374,max_y=-1584.5906,point=false},
    {name="FBI HQ",min_x=232.9287,max_x=427.3033,min_y=-1571.7903,max_y=-1485.9653,point=false},
    {name="ARES HQ",min_x=2762.7317,max_x=2852.2761,min_y=-1156.9515,max_y=-1040.8756,point=false},
    {name="MP1",min_x=1333.1392,max_x=1464.0436,min_y=-1439.5022,max_y=-1231.2352,point=true},
    {name="FFC",min_x=2423.988,max_x=2714.2747,min_y=-2158.8818,max_y=-2062.1416,point=true},
    {name="Drug Factory",min_x=17.9806,max_x=204.9483,min_y=-345.4443,max_y=-198.3929,point=true},
    {name="Blueberry Hospital",min_x=88.0542,max_x=142.472,min_y=-200.4079,max_y=-148.0842,point=false},
    {name="MF1",min_x=2056.9868,max_x=2306.6816,min_y=-2318.6392,max_y=-2271.5701,point=true},
    {name="MP2",min_x=2312.9573,max_x=2548.6943,min_y=-2054.2615,max_y=-1972.2751,point=true},
    {name="Drug House",min_x=2100.1726,max_x=2208.9001,min_y=-1728.1006,max_y=-1635.2883,point=true},
    {name="Crack Lab",min_x=2298.4644,max_x=2373.3162,min_y=-1208.7295,max_y=-1117.1232,point=true},
    {name="MF2",min_x=2238.957,max_x=2294.7288,min_y=-1139.167,max_y=-1027.7941,point=true},
    {name="AEC",min_x=2610.1086,max_x=2867.8977,min_y=-2581.8206,max_y=-2330.5796,point=true},
    {name="Sprunk Factory",min_x=1313.7975,max_x=1341.3224,min_y=215.729,max_y=327.1318,point=true},
    {name="MP3",min_x=2117.3782,max_x=2251.2034,min_y=-145.1033,max_y=37.5504,point=true},
    {name="MF3",min_x=-656.5953,max_x=-446.9016,min_y=-595.3939,max_y=-442.6551,point=true},
}

-- Interiors reuse the exterior location names and point flags. GTA shares
-- interior IDs across different maps, so the ID alone is never a match.
local interiors = {
    ["Drug House"] = {
        id=5, x=321.4866, y=1121.5527, radius=60,
        min_z=1073.8828, max_z=1093.8828,
    },
    ["Crack Lab"] = {
        id=5,
        -- One unit of XY margin also includes the known interior entry.
        min_x=2318.0588, max_x=2350.8315, min_y=-1189.2571, max_y=-1170.6425,
        min_z=1022.9766, max_z=1036.9766,
        entrance={id=5,x=2352.2275,y=-1180.7423,radius=5,min_z=1021.9766,max_z=1033.9766},
    },
    ["Drug Factory"] = {
        id=1, min_z=997.9554, max_z=1010.7222,
        polygon={
            {2204.3997,1555.9644}, {2204.3997,1547.3065},
            {2218.9817,1547.3325}, {2224.5552,1554.9347},
            {2225.6265,1573.1626}, {2231.1577,1573.1626},
            {2233.5505,1578.0958}, {2233.5510,1592.4717},
            {2231.1499,1597.7941}, {2226.5596,1621.1069},
            {2195.7124,1627.6812}, {2169.1184,1627.6812},
            {2168.6919,1593.8151}, {2168.7085,1581.6128},
            {2171.2827,1576.2745}, {2195.3899,1576.2628},
            {2214.3999,1579.7954}, {2215.3623,1566.9266},
            {2214.2354,1557.1410}, {2204.3997,1555.9750},
        },
    },
}

local function in_polygon(x, y, vertices)
    local inside = false
    local previous = vertices[#vertices]
    for _, vertex in ipairs(vertices) do
        local ax, ay = previous[1], previous[2]
        local bx, by = vertex[1], vertex[2]
        local dx, dy = bx - ax, by - ay
        -- Include corners and edges to account for saved coordinate rounding.
        local epsilon = 0.005
        if x >= math.min(ax, bx) - epsilon and x <= math.max(ax, bx) + epsilon
            and y >= math.min(ay, by) - epsilon and y <= math.max(ay, by) + epsilon
            and math.abs(dx * (y - ay) - dy * (x - ax)) <= epsilon * (math.abs(dx) + math.abs(dy)) then
            return true
        end
        if (ay > y) ~= (by > y) and x < ax + dx * (y - ay) / dy then
            inside = not inside
        end
        previous = vertex
    end
    return inside
end

local function in_interior(x, y, z, id, shape)
    if not shape or shape.id ~= id or z < shape.min_z or z > shape.max_z then return false end
    if shape.radius then
        local dx, dy = x - shape.x, y - shape.y
        return dx * dx + dy * dy <= shape.radius * shape.radius
    end
    if shape.polygon then return in_polygon(x, y, shape.polygon) end
    return Rules.in_box(x, y, shape)
end

function locations.find(x, y, z, interior, point_only)
    for _, location in ipairs(locations) do
        if not point_only or location.point then
            if interior == 0 and Rules.in_box(x, y, location) then return location end
            local shape=interiors[location.name]
            if shape and (in_interior(x,y,z,interior,shape) or in_interior(x,y,z,interior,shape.entrance)) then
                return location
            end
        end
    end
end

function locations.has_interior(name)
    return interiors[name]~=nil
end

return locations

end

package.preload['src.core.EventHandler'] = function()
-- Module: F:\2025\EDrive\dev\luapack\src\core\EventHandler.lua

local EventHandler = {}
EventHandler.__index = EventHandler

function EventHandler.new()
    local self = setmetatable({}, EventHandler)
    self.handlers = {}
    return self
end

function EventHandler:register(event_name, condition, action)
    self.handlers[event_name] = self.handlers[event_name] or {}

    table.insert(self.handlers[event_name], {
        condition = condition,
        action = action
    })
end

function EventHandler:process(event_name, ...)
    local handlers = self.handlers[event_name]
    if not handlers then return ... end

    local should_return_false = false
    local last_result = nil

    for _, handler in ipairs(handlers) do
        local ok_cond, match = pcall(handler.condition, ...)
        if not ok_cond then
            print(string.format("Error in condition for '%s': %s", event_name, match))
        elseif match then
            local ok_action, result
            if type(match) == "table" then
                ok_action, result = pcall(handler.action, table.unpack(match))
            else
                ok_action, result = pcall(handler.action, ...)
            end

            if not ok_action then
                print(string.format("Error in action for '%s': %s", event_name, result))
            elseif result == false then
                should_return_false = true
            elseif type(result) == "table" then
                if #result == select('#', ...) then
                    last_result = result
                else
                    print(string.format("Warning: Action for '%s' returned %d parameters, expected %d",
                        event_name, #result, select('#', ...)))
                end
            end
        end
    end

    if should_return_false then
        return false
    elseif last_result then
        return last_result
    end

    return true
end

return EventHandler

end

package.preload['src.core.GangImport'] = function()
-- Count numbered slots for completeness, but display only occupied ones.
local R=require('src.core.Rules')
local shared=require('src.shared')
local G={rows={},visible=false,importing=false,last_request=-300}
function G:refresh()
    local now=os.clock()
    if self.importing or now-self.last_request<6 then return end
    self.capture={started=now,slots={},names={},count=0,max=0}
    self.importing=true;self.last_request=now;self.error=nil
    samp_send_hidden_command('gangs')
end
function G:toggle()
    self.visible=not self.visible
    local now=os.clock()
    if not self.visible or (self.cached_at and now-self.cached_at<300) then return end
    self:refresh()
end
local function finish(timeout)
    local c=G.capture
    G.importing=false;G.capture=nil
    if timeout or c.bad or c.count==0 or c.max~=c.count then
        G.error='Incomplete gang list. Try Refresh again.'
        return
    end
    local rows={}
    for i=1,c.count do
        local row=c.slots[i]
        if not row.vacant then rows[#rows+1]=row end
    end
    G.rows=rows;G.slotCount=c.count;G.cached_at=os.clock()
end
shared.event_handler:register('SERVER_MESSAGE',function(color,text)
    return G.importing and {color,text} or false
end,function(color,text)
    local now=os.clock()
    local c=G.capture
    if now-c.started>6 then finish(true);return end
    text=text:gsub('^%s*%[%d%d:%d%d:%d%d%]%s*','')
    local plain=R.trim(R.strip(text))
    if plain=='Gangs:' then
        if c.header or c.count>0 then c.bad=true end
        c.header=true;return false
    end
    if not plain:match('^%*%s*%d+%.') or not (plain:find('| Leader:',1,true) or plain:match('|%s*Online:')) then return end
    local row=R.gang(text,color)
    c.last=now
    if not row or c.slots[row.id] then c.bad=true;return false end
    c.count=c.count+1;c.max=math.max(c.max,row.id);c.slots[row.id]=row
    if not row.vacant then
        local key=row.name:lower()
        if c.names[key] then c.bad=true end
        c.names[key]=true
    end
    return false
end)
shared.event_handler:register('PED_TICK',function()return G.importing end,function()
    local c=G.capture
    local quiet=G.slotCount and c.count<G.slotCount and 1 or 0.6
    if os.clock()-c.started>6 then finish(true)
    elseif c.last and os.clock()-c.last>=quiet then finish(false) end
end)
shared.event_handler:register('SERVER_CONNECTED',function()return true end,function()
    G.rows={};G.visible=false;G.importing=false;G.last_request=-300
    G.cached_at=nil;G.capture=nil;G.slotCount=nil;G.error=nil
end)
return G

end

package.preload['src.core.HotkeyManager'] = function()
-- Module: F:\2025\EDrive\dev\luapack\src\core\HotkeyManager.lua

local bit = require("bit")
local fa = require("fAwesome7")
local imgui = require("upmimgui")
local vk = require("vkeys")
local wm = require("windows.message")

local HotkeyManager = {}
HotkeyManager.__index = HotkeyManager

HotkeyManager.MAX_COMBO = 2

HotkeyManager.TEXT = {
    WAIT = "Press a key / hold two keys...",
    NONE = "None"
}

local MOUSE_BUTTONS={{1,0x201,0x202,0},{2,0x204,0x205,0},{4,0x207,0x208,0},
        {5,0x20B,0x20C,65536},{6,0x20B,0x20C,131072}}

local function _get_modifier_key(key, lparam)
    if key == vk.VK_MENU then
        return bit.band(lparam, 0x01000000) ~= 0 and vk.VK_RMENU or vk.VK_LMENU
    elseif key == vk.VK_SHIFT then
        local scan = bit.band(bit.rshift(lparam, 16), 0xFF)
        return scan == 0x36 and vk.VK_RSHIFT or vk.VK_LSHIFT
    elseif key == vk.VK_CONTROL then
        return bit.band(lparam, 0x01000000) ~= 0 and vk.VK_RCONTROL or vk.VK_LCONTROL
    end
    return key
end

local function _keys_to_string(keys)
    local t = {}
    for i, k in ipairs(keys) do
        t[i] = vk.id_to_name(k) or tostring(k)
    end
    return table.concat(t, " + ")
end

local function _is_key_combo_taken(registered, keys, except)
    for name, data in pairs(registered) do
        if name ~= except and #data.keys > 0 and #data.keys == #keys then
            local match = true

            for i, k in ipairs(keys) do
                local found=false
                for _,other in ipairs(data.keys) do if k==other then found=true;break end end
                if not found then
                    match = false
                    break
                end
            end

            if match then return true end
        end
    end
    return false
end

local function _cancel_edit(self)
    if self.edit_target then
        self.registered[self.edit_target].keys = self.backup_keys
    end
    self.edit_mode = false
    self.edit_target = nil
    self.edit_recorded = {}
    self.pressed = {}
end

local function _confirm_edit(self)
    if self.edit_target then
        if #self.edit_recorded > 0 and _is_key_combo_taken(self.registered, self.edit_recorded, self.edit_target) then
            _cancel_edit(self)
            return
        end

        local hot = self.registered[self.edit_target]
        hot.keys = self.edit_recorded
        hot.new_keys = self.edit_recorded
    end

    self.edit_mode = false
    self.edit_target = nil
    self.edit_recorded = {}
    self.pressed = {}
end

local function _handle_edit_key_down(self,key)
    -- Capture only keys that overlap physically; release commits immediately.
    if #self.edit_recorded==0 then
        for _,mod in ipairs({vk.VK_LCONTROL,vk.VK_RCONTROL,vk.VK_LSHIFT,vk.VK_RSHIFT,vk.VK_LMENU,vk.VK_RMENU}) do
            if mod~=key and self.pressed[mod] and #self.edit_recorded<self.MAX_COMBO-1 then
                self.edit_recorded[#self.edit_recorded+1]=mod
            end
        end
    end
    for _,k in ipairs(self.edit_recorded) do if k==key then return end end
    if #self.edit_recorded<self.MAX_COMBO then self.edit_recorded[#self.edit_recorded+1]=key end
end

local function clear_key(key)
    return key==vk.VK_ESCAPE or key==vk.VK_BACK or key==vk.VK_DELETE
end

function HotkeyManager:claims_escape()
    return self.cleared_key==vk.VK_ESCAPE or self.edit_target~=nil or self.hovered_editor~=nil
end

local function _try_execute_hotkeys(self)
    if isGameWindowForeground and not isGameWindowForeground()then return end
    if sampGetGamestate and sampGetGamestate()~=3 then return end
    if sampIsLocalPlayerSpawned and not sampIsLocalPlayerSpawned()then return end
    local list = {}

    for name, data in pairs(self.registered) do
        if name ~= self.edit_target and #data.keys > 0 and not is_cursor_active() and not sampIsChatInputActive() and not sampIsDialogActive() and not require("src.ui.MainWindow"):is_open() then
            table.insert(list, { name = name, keys = data.keys, cb = data.cb })
        end
    end

    table.sort(list, function(a, b) return #a.keys > #b.keys end)

    for _, hotkey in ipairs(list) do
        if self:is_combo_active(hotkey.keys) and type(hotkey.cb) == "function" then
            if not self.triggered[hotkey.name] then
                self.triggered[hotkey.name] = true
                local ok,err=pcall(hotkey.cb,hotkey.name)
                if not ok then print(string.format("Error in hotkey '%s': %s",hotkey.name,tostring(err)))end
                break
            end
        else
            self.triggered[hotkey.name] = nil
        end
    end
end

local function _on_window_message(self, msg, wparam, lparam)
    if msg == wm.WM_SETFOCUS or msg == wm.WM_KILLFOCUS then
        self.pressed = {}
        self.triggered = {}
        self.ui_release=true
        self.mouse_needs_sync=true

        self.edit_mode = false
        self.edit_target = nil
        self.edit_recorded = {}
        self.hovered_editor = nil
        self.cleared_key = nil

        return
    end

    if msg==wm.WM_MOUSEMOVE then self.hovered_editor=nil;return end

    local mouse_down = {[0x201]=1,[0x204]=2,[0x207]=4}
    local mouse_up = {[0x202]=1,[0x205]=2,[0x208]=4}
    local mouse_key = mouse_down[msg] or mouse_up[msg]
    if msg==0x20B or msg==0x20C then mouse_key=bit.rshift(wparam,16)==1 and 5 or 6 end
    local is_down = (msg == wm.WM_KEYDOWN or msg == wm.WM_SYSKEYDOWN or mouse_down[msg]~=nil or msg==0x20B)
    local is_up = (msg == wm.WM_KEYUP or msg == wm.WM_SYSKEYUP or mouse_up[msg]~=nil or msg==0x20C)
    if not (is_down or is_up) then return end

    local key = mouse_key or _get_modifier_key(wparam, lparam)

    if is_down then
        if clear_key(key) and (self.edit_target or self.hovered_editor or self.cleared_key==key) then
            local hotkey=self.registered[self.edit_target or self.hovered_editor]
            if hotkey then
                hotkey.keys={}
                hotkey.new_keys=hotkey.keys
                self.edit_mode=false
                self.edit_target=nil
                self.edit_recorded={}
                self.pressed={}
                self.ui_release=true
            end
            self.cleared_key=key
            consumeWindowMessage(true,true)
            return
        end
        if not self.pressed[key] then
            self.pressed[key] = true
            if self.edit_mode then
                _handle_edit_key_down(self, key)
                consumeWindowMessage(true, true)
            else
                _try_execute_hotkeys(self)
            end
        end
    else
        if self.cleared_key==key then
            self.cleared_key=nil
            consumeWindowMessage(true,true)
            return
        end
        local recording=self.edit_mode
        if recording then
            for _,k in ipairs(self.edit_recorded) do
                if k==key then _confirm_edit(self);self.ui_release=true;break end
            end
            consumeWindowMessage(true,true)
        end
        self.pressed[key] = nil
        for name, data in pairs(self.registered) do
            for _, k in ipairs(data.keys) do
                if k == key then
                    self.triggered[name] = nil
                    break
                end
            end
        end
    end
end

function HotkeyManager.new()
    local self = setmetatable({}, HotkeyManager)
    self.registered = {}
    self.pressed = {}
    self.edit_mode = false
    self.edit_target = nil
    self.edit_recorded = {}
    self.backup_keys = {}
    self.triggered = {}
    self.mouse_needs_sync=true

    addEventHandler("onWindowMessage", function(msg, wparam, lparam)
        _on_window_message(self, msg, wparam, lparam)
    end)

    return self
end

-- GTA can consume mouse input without delivering a matching WM button event.
-- Feed physical transitions through the same path; existing WM events deduplicate.
function HotkeyManager:update()
    if not isKeyDown or self.edit_mode then return end
    if isGameWindowForeground and not isGameWindowForeground() then
        self.mouse_needs_sync=true;self.pressed={};self.triggered={};return
    end

    if self.mouse_needs_sync then
        self.triggered={}
        for _,button in ipairs(MOUSE_BUTTONS)do self.pressed[button[1]]=isKeyDown(button[1])or nil end
        self.mouse_needs_sync=false
        return
    end
    for _,button in ipairs(MOUSE_BUTTONS)do
        local down=isKeyDown(button[1])
        if down and not self.pressed[button[1]] then _on_window_message(self,button[2],button[4],0)
        elseif not down and self.pressed[button[1]] then _on_window_message(self,button[3],button[4],0)end
    end
end

function HotkeyManager:register(name, keys, cb)
    if self.registered[name] then return false end

    if keys and #keys > 0 and _is_key_combo_taken(self.registered, keys) then
        return false
    end

    self.registered[name] = { keys = keys or {}, cb = cb }
    return true
end

function HotkeyManager:unregister(name)
    if not self.registered[name] then return false end

    self.registered[name] = nil
    return true
end

function HotkeyManager:update_keys(name, keys)
    if not self.registered[name] then return false end

    if keys and #keys > 0 and _is_key_combo_taken(self.registered, keys, name) then
        return false
    end

    self.registered[name].keys = keys
    return true
end

function HotkeyManager:update_callback(name, cb)
    if not self.registered[name] then return false end

    self.registered[name].cb = cb
    return true
end

function HotkeyManager:is_combo_active(combo)
    if #combo == 0 then
        return false
    end

    for _, k in ipairs(combo) do
        if not self.pressed[k] then
            return false
        end
    end

    return true
end

function HotkeyManager:start_editing(name)
    local hotkey = self.registered[name]
    if not hotkey then
        return false
    end

    self.edit_mode = true
    self.edit_target = name
    self.edit_recorded = {}
    self.backup_keys = {}
    self.pressed = {}
    if isKeyDown then
        for _,mod in ipairs({vk.VK_LCONTROL,vk.VK_RCONTROL,vk.VK_LSHIFT,vk.VK_RSHIFT,vk.VK_LMENU,vk.VK_RMENU}) do
            if isKeyDown(mod) then self.pressed[mod]=true end
        end
    end

    for i, k in ipairs(hotkey.keys) do
        self.backup_keys[i] = k
    end

    return true
end

function HotkeyManager:get_edit_status()
    if not self.edit_mode then return nil end

    if #self.edit_recorded > 0 then
        return _keys_to_string(self.edit_recorded) .. " (release to set)"
    end

    return self.TEXT.WAIT
end

function HotkeyManager:get_all()
    local t = {}

    for name, data in pairs(self.registered) do
        t[name] = {
            keys = data.keys,
            text = (#data.keys > 0) and _keys_to_string(data.keys) or "None"
        }
    end

    return t
end

function HotkeyManager:flush_ui_input()
    if not self.ui_release then return end
    self.ui_release=false
    if imgui.ClearActiveID then imgui.ClearActiveID() end
    imgui.GetIO():ClearInputKeys()
end

function HotkeyManager:draw_key_editor(name, size)
    local hotkey = self.registered[name]
    if not hotkey then
        imgui.AnimButton("Missing bind: " .. name, size)
        return
    end

    local text
    if self.edit_target == name then
        text = self:get_edit_status()
    else
        text = (#hotkey.keys > 0) and _keys_to_string(hotkey.keys) or self.TEXT.NONE
    end

    if imgui.AnimButton(fa("KEYBOARD") .. " " .. text .. "##" .. name, size) then
        self:start_editing(name)
    end
    if imgui.IsItemHovered() then self.hovered_editor=name end

    if hotkey.new_keys then
        local nk = hotkey.new_keys
        hotkey.new_keys = nil
        return nk
    end
end

return HotkeyManager

end

package.preload['src.core.Package'] = function()
local Files=require('src.utils.UpdateFiles')
local open_browser=require('src.utils.Browser')
local Package={}

local release_url='https://github.com/Garries420/LeoneMenu/releases/latest'
local function show_link()
    sampAddChatMessage('{1E3348}[Leone Menu] {FFFFFF}Full package required. '..release_url,-1)
end
local function open_release()
    local ok,opened=pcall(open_browser,release_url)
    if not ok or not opened then show_link() end
end

function Package.prompt(version,recovery,acknowledge)
    local reason=recovery and 'Required files are missing or have changed.'
        or 'This update adds files that the Lua updater cannot install.'
    local body=table.concat({
        '{FF4444}CLOSE GTA BEFORE INSTALLING',
        '',
        '{FFFFFF}'..reason,
        '',
        '{90B9FF}1. {FFFFFF}Download the latest {FFE29A}Leone Menu RAR{FFFFFF} from GitHub.',
        '{90B9FF}2. {FFFFFF}Close GTA San Andreas completely.',
        '{90B9FF}3. {FFFFFF}Extract the {FFE29A}moonloader{FFFFFF} folder into your GTA folder.',
        '    Merge the folders and choose {FFE29A}Replace{FFFFFF} when asked.',
        '',
        recovery and '{BDC9DB}Type /leone to reopen the download page.'
            or '{BDC9DB}You can keep playing on your current version until then.'
    },'\n')
    local dialogs=require('src.ui.Dialogs')
    dialogs.cancel('package_update')
    dialogs.show('Leone Menu '..version..' - Full package required',body,0,'GitHub',function()
        if acknowledge then acknowledge() end
        open_release()
    end,false,nil,'package_update')
end

function Package.check(files)
    for path,digest in pairs(files) do
        local data=Files.read(path)
        if not data or Files.sha256(data)~=digest then return false,path end
    end
    return true
end

function Package.recover(version,fingerprint,path)
    script_name('Leone Menu')
    script_version(version)
    script_authors('Kev','Futurestunt','Garry')
    print('[Leone Menu] Required package file is missing or differs: '..path)

    function main()
        while not isSampAvailable() do wait(0) end
        local directory='config/Leone Menu'
        for _,folder in ipairs({'config',directory}) do
            local absolute=Files.path(folder)
            if not doesDirectoryExist(absolute) then createDirectory(absolute) end
        end
        sampRegisterChatCommand('leone',open_release)
        local acknowledgement=directory..'/package-warning-'..fingerprint..'.txt'
        if Files.read(acknowledgement)~='acknowledged\n' then
            while not sampIsLocalPlayerSpawned() or not doesCharExist(PLAYER_PED) or isCharInAnyCar(PLAYER_PED) do wait(250) end
            local Dialogs=require('src.ui.Dialogs')
            Dialogs.start(true)
            Package.prompt(version,true,function()
                Files.write(acknowledgement,'acknowledged\n')
            end)
        else
            show_link()
        end
        wait(-1)
    end
end

return Package

end

package.preload['src.core.Rules'] = function()
-- Pure parsing/selection rules shared by runtime and local tests.
local R={}
function R.strip(s) return (s:gsub('{%x%x%x%x%x%x}',''):gsub('~%a~','')) end
function R.trim(s) return s:match('^%s*(.-)%s*$') end
function R.skins(text)
    local out,seen={},{}
    if type(text)~='string' or text:find('[^%d,%s]') then return nil end
    for n in text:gmatch('%d+') do
        n=tonumber(n)
        if n>311 or n==74 then return nil end
        if not seen[n] then out[#out+1]=n;seen[n]=true end
    end
    if #out==0 then return nil end
    return out
end
local function alliance_roster(text)
    local roster, seen = {}, {}
    for line in text:gmatch('[^\r\n]+') do
        line = R.trim(line)
        if line ~= '' then
            local short, name, color = line:match("^([%w ._'%-]+)|([^|]+)|%s*(%x%x%x%x%x%x)$")
            if not short then return nil end
            short, name = R.trim(short), R.trim(name)
            local key = short:lower()
            if not short:match('^%w') or #short > 24 or name == '' or name:find('%c') or seen[key] then
                return nil
            end
            seen[key] = true
            roster[#roster + 1] = {short = short, name = name, color = tonumber(color, 16)}
        end
    end
    return roster
end

function R.alliance(html)
    local version=tonumber(html:match('<meta%s+name="leone%-skins%-version"%s+content="(%d+)"%s*/?>'))
    local ids=html:match('<pre%s+id="alliance%-skins">%s*([^<]+)</pre>')
    local skins=ids and R.skins(R.trim(ids))
    if not version or not skins then return nil end
    local date=html:match('<meta%s+name="leone%-skins%-date"%s+content="([^"]+)"%s*/?>')
    if date and not date:match('^%d%d/%d%d/%d%d%d%d %d%d:%d%d[AP]M CES?T$') then return nil end
    local roster
    local roster_tag = '<pre id="alliance-gangs">'
    if html:find(roster_tag, 1, true) then
        local rows = html:match('<pre id="alliance%-gangs">([^<]*)</pre>')
        roster = rows and alliance_roster(rows)
        if not roster then return nil end
    end
    return {version=version,skins=skins,date=date,roster=roster}
end
function R.html_skins(html)
    if type(html)~='string' or #html>131072 then return nil end
    local document=html:lower():gsub('^\239\187\191',''):gsub('<!%-%-.-%-%->',' ')
    local content=document:match('<pre%s[^>]-id%s*=%s*"alliance%-skins"[^>]*>(.-)</pre%s*>')
        or document:match('<pre%s*>(.-)</pre%s*>') or document:match('<pre%s[^>]*>(.-)</pre%s*>')
        or document:match('<body%s*>(.-)</body%s*>') or document:match('<body%s[^>]*>(.-)</body%s*>') or document
    local list_tags={br=true,p=true,div=true,ul=true,ol=true,li=true,code=true,span=true}
    content=content:gsub('&nbsp;',' '):gsub('</?([%a]+)[^>]*>',function(tag)
        return list_tags[tag] and ' ' or '?'
    end)
    return R.skins(content)
end
function R.frequency(text)
    local body=R.strip(text):match('^%s*Family MOTD:%s*(.+)')
    if not body then return nil end
    local n=body:lower():match('%f[%a]f:%s*(%-?%d+)') or body:lower():match('%f[%a]freq:%s*(%-?%d+)')
        or body:match('^%-?%d+')
    if n and #n:gsub('^-','')<=8 then return tonumber(n) end
end
function R.in_box(x,y,b)
    return x>=b.min_x and x<=b.max_x and y>=b.min_y and y<=b.max_y
end
-- The main Black Market interior. Other markets have different coordinates.
function R.in_maximus_club(x,y,z)
    return z>=3091.9492 and z<=3118.9231 and x>=-838.8387 and x<=-788.4310
        and y>=1084.3008 and y<=1159.1694
end
function R.matches(query,players)
    local exact,partial={},{}
    query=query:lower():gsub(' ','_')
    for _,p in ipairs(players) do
        local name=p.name:lower()
        if (query:match('^%d+$') and p.id==tonumber(query)) or name==query then exact[#exact+1]=p
        elseif not query:match('^%d+$') and name:find(query,1,true) then partial[#partial+1]=p end
    end
    return #exact>0 and exact or partial
end
function R.gang(text,color)
    local plain=R.trim(R.strip(text))
    local id,name,leader,fields=plain:match('^%*%s*(%d+)%.%s*(.-)%s*|%s*Leader:%s*(.-)%s*|%s*(.+)$')
    id=tonumber(id)
    if not id or id<1 or name=='' or leader=='' then return end
    local members,online=fields:match('^Members:%s*(%d+)%s*|%s*Online:%s*(%d+)$')
    online=online or fields:match('^Online:%s*(%d+)$')
    if not online then return end
    local function empty(s) return s:lower()=='none' or s:lower()=='empty' end
    if empty(name) then
        if empty(leader) and tonumber(online)==0 and (not members or tonumber(members)==0) then
            return {id=id,vacant=true}
        end
        return
    end
    local prefix=text:match('^(.-)|') or ''
    local hex
    for tag,rest in prefix:gmatch('{(%x%x%x%x%x%x)}([^{}]*)') do
        if rest:find(name,1,true) then hex=tag end
    end
    return {id=id,name=name,hex=(hex or string.format('%08X',color%4294967296):sub(1,6)):upper()}
end
local point_codes={
    ['fossil fuel company']='FFC', ['materials pickup 1']='MP1',
    ['drug factory']='DF', ['materials factory 1']='MF1',
    ['drug house']='DH', ['materials pickup 2']='MP2',
    ['crack lab']='CL', ['materials factory 2']='MF2',
    ['auto export company']='AEC', ['materials pickup 3']='MP3',
    ['sprunk factory']='SF', ['materials factory 3']='MF3',
}
function R.point_code(name)
    local key=R.trim(R.strip(name or '')):lower():gsub('%s+',' '):gsub('^the ','')
    return point_codes[key]
end
function R.capture_time(hours)
    if hours==0 then return 'Currently available' end
    return hours==1 and '1 hour' or (hours..' hours')
end
function R.next_capture(rows,active,limit)
    local best
    for name,row in pairs(rows) do
        -- A turf coordinate with no server data also starts at zero.
        local hours=row.hours
        if name~=active and (hours>0 or (hours==0 and row.known))
            and (hours<limit or (best and hours==limit and name<best)) then
            best,limit=name,hours
        end
    end
    return best
end
function R.short_turf(name)
    name=R.trim(R.strip(name or ''))
    local short={['Pershing Square']='Pershing Sq.',['East Los Santos East']='East LS (E)',
        ['East Los Santos West']='East LS (W)',['Downtown Los Santos']='Downtown LS',
        ['Mulholland Intersection']='Mulholland Int.',['North Willowfield']='N. Willowfield',
        ['South Willowfield']='S. Willowfield',['Santa Maria Beach']='Santa Maria',
        ['Playa del Seville']='Playa Seville'}
    return short[name] or name
end
function R.newer(a,b)
    local function parts(v)
        local x,y,z,suffix=v:match('^v?(%d+)%.(%d+)%.(%d+)(.*)$')
        if not x or (suffix~='' and not suffix:match('^[-+][%w.+%-]+$')) then return nil end
        local pre=suffix:match('^%-([^+]+)')
        return {tonumber(x),tonumber(y),tonumber(z)},pre
    end
    local pa,pre_a=parts(a);local pb,pre_b=parts(b)
    if not pa or not pb then return false end
    for i=1,3 do if pa[i]~=pb[i] then return pa[i]>pb[i] end end
    if not pre_a or not pre_b then return not pre_a and pre_b~=nil end
    local aa,bb={},{}
    for v in pre_a:gmatch('[^.]+') do aa[#aa+1]=v end
    for v in pre_b:gmatch('[^.]+') do bb[#bb+1]=v end
    for i=1,math.max(#aa,#bb) do
        if not aa[i] then return false elseif not bb[i] then return true end
        if aa[i]~=bb[i] then
            local na,nb=tonumber(aa[i]),tonumber(bb[i])
            if na and nb then return na>nb elseif na then return false elseif nb then return true end
            return aa[i]>bb[i]
        end
    end
    return false
end
return R

end

package.preload['src.core.SkinCatalog'] = function()
return {
    {id=0,width=165,height=300},
    {id=1,width=165,height=300},
    {id=2,width=165,height=300},
    {id=3,width=165,height=300},
    {id=4,width=165,height=300},
    {id=5,width=165,height=300},
    {id=6,width=165,height=300},
    {id=7,width=165,height=300},
    {id=8,width=165,height=300},
    {id=9,width=165,height=300},
    {id=10,width=165,height=300},
    {id=11,width=165,height=300},
    {id=12,width=165,height=300},
    {id=13,width=165,height=300},
    {id=14,width=165,height=300},
    {id=15,width=165,height=300},
    {id=16,width=165,height=300},
    {id=17,width=165,height=300},
    {id=18,width=183,height=332},
    {id=19,width=165,height=300},
    {id=20,width=165,height=300},
    {id=21,width=165,height=300},
    {id=22,width=165,height=300},
    {id=23,width=165,height=300},
    {id=24,width=165,height=300},
    {id=25,width=165,height=300},
    {id=26,width=165,height=300},
    {id=27,width=165,height=300},
    {id=28,width=165,height=300},
    {id=29,width=165,height=300},
    {id=30,width=165,height=300},
    {id=31,width=165,height=300},
    {id=32,width=165,height=300},
    {id=33,width=165,height=300},
    {id=34,width=165,height=300},
    {id=35,width=165,height=300},
    {id=36,width=165,height=300},
    {id=37,width=165,height=300},
    {id=38,width=165,height=300},
    {id=39,width=165,height=300},
    {id=40,width=165,height=300},
    {id=41,width=165,height=300},
    {id=42,width=165,height=300},
    {id=43,width=165,height=300},
    {id=44,width=165,height=300},
    {id=45,width=165,height=300},
    {id=46,width=165,height=300},
    {id=47,width=165,height=300},
    {id=48,width=165,height=300},
    {id=49,width=165,height=300},
    {id=50,width=165,height=300},
    {id=51,width=165,height=300},
    {id=52,width=165,height=300},
    {id=53,width=165,height=300},
    {id=54,width=165,height=300},
    {id=55,width=165,height=300},
    {id=56,width=165,height=300},
    {id=57,width=165,height=300},
    {id=58,width=165,height=300},
    {id=59,width=165,height=300},
    {id=60,width=165,height=300},
    {id=61,width=165,height=300},
    {id=62,width=165,height=300},
    {id=63,width=165,height=300},
    {id=64,width=165,height=300},
    {id=65,width=165,height=300},
    {id=66,width=165,height=300},
    {id=67,width=165,height=300},
    {id=68,width=165,height=300},
    {id=69,width=165,height=300},
    {id=70,width=165,height=300},
    {id=71,width=165,height=300},
    {id=72,width=165,height=300},
    {id=73,width=165,height=300},
    {id=75,width=165,height=300},
    {id=76,width=165,height=300},
    {id=77,width=165,height=300},
    {id=78,width=165,height=300},
    {id=79,width=165,height=300},
    {id=80,width=165,height=300},
    {id=81,width=165,height=300},
    {id=82,width=165,height=300},
    {id=83,width=165,height=300},
    {id=84,width=165,height=300},
    {id=85,width=165,height=300},
    {id=86,width=165,height=300},
    {id=87,width=165,height=300},
    {id=88,width=165,height=300},
    {id=89,width=165,height=300},
    {id=90,width=165,height=300},
    {id=91,width=165,height=300},
    {id=92,width=165,height=300},
    {id=93,width=165,height=300},
    {id=94,width=165,height=300},
    {id=95,width=165,height=300},
    {id=96,width=165,height=300},
    {id=97,width=165,height=300},
    {id=98,width=165,height=300},
    {id=99,width=165,height=300},
    {id=100,width=165,height=300},
    {id=101,width=165,height=300},
    {id=102,width=165,height=300},
    {id=103,width=165,height=300},
    {id=104,width=165,height=300},
    {id=105,width=165,height=300},
    {id=106,width=165,height=300},
    {id=107,width=165,height=300},
    {id=108,width=165,height=300},
    {id=109,width=165,height=300},
    {id=110,width=165,height=300},
    {id=111,width=165,height=300},
    {id=112,width=165,height=300},
    {id=113,width=165,height=300},
    {id=114,width=165,height=300},
    {id=115,width=165,height=300},
    {id=116,width=165,height=300},
    {id=117,width=165,height=300},
    {id=118,width=165,height=300},
    {id=119,width=165,height=300},
    {id=120,width=165,height=300},
    {id=121,width=165,height=300},
    {id=122,width=165,height=300},
    {id=123,width=165,height=300},
    {id=124,width=165,height=300},
    {id=125,width=165,height=300},
    {id=126,width=165,height=300},
    {id=127,width=165,height=300},
    {id=128,width=165,height=300},
    {id=129,width=165,height=300},
    {id=130,width=165,height=300},
    {id=131,width=165,height=300},
    {id=132,width=165,height=300},
    {id=133,width=165,height=300},
    {id=134,width=165,height=300},
    {id=135,width=165,height=300},
    {id=136,width=165,height=300},
    {id=137,width=165,height=300},
    {id=138,width=165,height=300},
    {id=139,width=165,height=300},
    {id=140,width=165,height=300},
    {id=141,width=165,height=300},
    {id=142,width=165,height=300},
    {id=143,width=165,height=300},
    {id=144,width=165,height=300},
    {id=145,width=165,height=300},
    {id=146,width=165,height=300},
    {id=147,width=165,height=300},
    {id=148,width=165,height=300},
    {id=149,width=165,height=300},
    {id=150,width=165,height=300},
    {id=151,width=165,height=300},
    {id=152,width=165,height=300},
    {id=153,width=165,height=300},
    {id=154,width=165,height=300},
    {id=155,width=165,height=300},
    {id=156,width=165,height=300},
    {id=157,width=165,height=300},
    {id=158,width=165,height=300},
    {id=159,width=165,height=300},
    {id=160,width=165,height=300},
    {id=161,width=165,height=300},
    {id=162,width=165,height=300},
    {id=163,width=165,height=300},
    {id=164,width=165,height=300},
    {id=165,width=165,height=300},
    {id=166,width=165,height=300},
    {id=167,width=165,height=300},
    {id=168,width=165,height=300},
    {id=169,width=165,height=300},
    {id=170,width=165,height=300},
    {id=171,width=165,height=300},
    {id=172,width=165,height=300},
    {id=173,width=165,height=300},
    {id=174,width=165,height=300},
    {id=175,width=165,height=300},
    {id=176,width=165,height=300},
    {id=177,width=165,height=300},
    {id=178,width=165,height=300},
    {id=179,width=165,height=300},
    {id=180,width=165,height=300},
    {id=181,width=165,height=300},
    {id=182,width=165,height=300},
    {id=183,width=165,height=300},
    {id=184,width=165,height=300},
    {id=185,width=165,height=300},
    {id=186,width=165,height=300},
    {id=187,width=165,height=300},
    {id=188,width=165,height=300},
    {id=189,width=165,height=300},
    {id=190,width=165,height=300},
    {id=191,width=165,height=300},
    {id=192,width=165,height=300},
    {id=193,width=165,height=300},
    {id=194,width=165,height=300},
    {id=195,width=165,height=300},
    {id=196,width=165,height=300},
    {id=197,width=165,height=300},
    {id=198,width=165,height=300},
    {id=199,width=165,height=300},
    {id=200,width=165,height=300},
    {id=201,width=165,height=300},
    {id=202,width=165,height=300},
    {id=203,width=165,height=300},
    {id=204,width=165,height=300},
    {id=205,width=165,height=300},
    {id=206,width=165,height=300},
    {id=207,width=165,height=300},
    {id=208,width=165,height=300},
    {id=209,width=165,height=300},
    {id=210,width=165,height=300},
    {id=211,width=165,height=300},
    {id=212,width=165,height=300},
    {id=213,width=165,height=300},
    {id=214,width=165,height=300},
    {id=215,width=165,height=300},
    {id=216,width=165,height=300},
    {id=217,width=165,height=300},
    {id=218,width=165,height=300},
    {id=219,width=165,height=300},
    {id=220,width=165,height=300},
    {id=221,width=165,height=300},
    {id=222,width=165,height=300},
    {id=223,width=165,height=300},
    {id=224,width=165,height=300},
    {id=225,width=165,height=300},
    {id=226,width=165,height=300},
    {id=227,width=165,height=300},
    {id=228,width=165,height=300},
    {id=229,width=165,height=300},
    {id=230,width=165,height=300},
    {id=231,width=165,height=300},
    {id=232,width=165,height=300},
    {id=233,width=165,height=300},
    {id=234,width=165,height=300},
    {id=235,width=165,height=300},
    {id=236,width=165,height=300},
    {id=237,width=165,height=300},
    {id=238,width=165,height=300},
    {id=239,width=165,height=300},
    {id=240,width=165,height=300},
    {id=241,width=165,height=300},
    {id=242,width=165,height=300},
    {id=243,width=165,height=300},
    {id=244,width=165,height=300},
    {id=245,width=165,height=300},
    {id=246,width=165,height=300},
    {id=247,width=165,height=300},
    {id=248,width=165,height=300},
    {id=249,width=165,height=300},
    {id=250,width=165,height=300},
    {id=251,width=165,height=300},
    {id=252,width=165,height=300},
    {id=253,width=165,height=300},
    {id=254,width=165,height=300},
    {id=255,width=165,height=300},
    {id=256,width=165,height=300},
    {id=257,width=165,height=300},
    {id=258,width=165,height=300},
    {id=259,width=165,height=300},
    {id=260,width=165,height=300},
    {id=261,width=165,height=300},
    {id=262,width=165,height=300},
    {id=263,width=165,height=300},
    {id=264,width=165,height=300},
    {id=268,width=165,height=300},
    {id=269,width=165,height=300},
    {id=270,width=165,height=300},
    {id=271,width=165,height=300},
    {id=272,width=165,height=300},
    {id=273,width=165,height=300},
    {id=289,width=165,height=300},
    {id=290,width=165,height=300},
    {id=291,width=165,height=300},
    {id=292,width=165,height=300},
    {id=293,width=165,height=300},
    {id=294,width=165,height=300},
    {id=295,width=165,height=300},
    {id=296,width=165,height=300},
    {id=297,width=165,height=300},
    {id=298,width=165,height=300},
    {id=299,width=165,height=300},
}

end

package.preload['src.core.Timer'] = function()
-- Module: F:\2025\EDrive\dev\luapack\src\core\Timer.lua

local Timer = {}
Timer.__index = Timer

function Timer.new(interval)
    local self = setmetatable({}, Timer)
    self.interval = interval
    self.temp_interval = nil
    self.last_triggered = os.clock()
    self.paused = false
    self.paused_elapsed = 0
    return self
end

function Timer:get_active_interval()
    return self.temp_interval or self.interval[0] or 0
end

function Timer:is_ready()
    if self.paused then
        return false
    end
    local active_interval = self:get_active_interval()
    return (os.clock() - self.last_triggered) >= active_interval
end

function Timer:trigger()
    self.last_triggered = os.clock()
    self.paused = false
    self.paused_elapsed = 0
    self.temp_interval = nil
end

function Timer:time_remaining()
    local active_interval = self:get_active_interval()
    local elapsed = self.paused and self.paused_elapsed or (os.clock() - self.last_triggered)
    return math.max(0, active_interval - elapsed)
end

function Timer:set_interval(interval)
    self.interval[0] = interval
    self.temp_interval = nil
end

function Timer:set_temp_interval(interval)
    self.temp_interval = interval
    self.last_triggered = os.clock()
end

function Timer:pause()
    if not self.paused then
        self.paused_elapsed = os.clock() - self.last_triggered
        self.paused = true
    end
end

function Timer:resume()
    if self.paused then
        self.last_triggered = os.clock() - self.paused_elapsed
        self.paused = false
        self.paused_elapsed = 0
    end
end

function Timer:is_paused()
    return self.paused
end

return Timer

end

package.preload['src.core.UpdateHandoff'] = function()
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

end

package.preload['src.core.Updates'] = function()
local Config=require('src.core.Config')
local R=require('src.core.Rules')
local default_roster=require('src.core.AllianceRoster')
local Http=require('src.utils.AsyncHttpRequest')
local json=require('dkjson')
local U={version='1.2.9',runtime=5,status='Menu update check pending',skins_status='Using bundled alliance skins',busy=false,skins_busy=false}
local base='https://garries420.github.io/LeoneMenu/'
local skin_base='https://leone.lol/'
local menu_url=base..'LeoneMenu.lua'
local cache='config/Leone Menu/alliance-skins.html'
local completed,http_request
local startup_checked,manual_queued,manual_skins=false,false,false
local next_skins_at=0
local skin_interval=30
local initial={68,94,62,221,214,229,234,235,261,272,43,91,76,132,137,209,212,230,236,107,195,270,269,271,106}
U.alliance={version=2,skins=initial}
U.sha256=require('src.utils.UpdateFiles').sha256
function U.is_alliance(id) for _,v in ipairs(U.alliance.skins) do if v==id then return true end end return false end
function U.get_alliance_roster() return U.alliance.roster or default_roster end
local function request(url,timeout,success,failure)
    local ok,err=pcall(function()
        http_request=Http:new('GET',url,nil,timeout,true):then_(function(response)
            completed=function() success(response) end
        end):catch(function()
            completed=failure
        end)
    end)
    if not ok then
        print('[Leone Menu] Could not start update request: '..tostring(err))
        completed=failure
    end
end
local function valid_manifest(m)
    return type(m)=='table' and type(m.version)=='number' and m.version%1==0 and type(m.path)=='string'
        and m.path:match('^skins/alliance%-skins%-%d%d%d%d%-%d%d%-%d%d_%d%d%-%d%d%-%d%d_CES?T%.html$')
        and type(m.sha256)=='string' and #m.sha256==64 and m.sha256:match('^%x+$')
end

local cached_hash
local function apply_skins(m,html)
    if type(html)~='string' or #html>65536 or m.version<U.alliance.version or U.sha256(html)~=m.sha256:lower() then return end
    local parsed=R.alliance(html)
    if not parsed or not parsed.date or not parsed.roster or parsed.version~=m.version then return end
    local changed=parsed.version>U.alliance.version
    U.alliance=parsed
    local saved=cached_hash==m.sha256 or Config.write(cache,html)
    if saved then cached_hash=m.sha256 end
    if changed and U.on_roster_update then U.on_roster_update() end
    if not saved then return 'Alliance skins updated for this session only (cache unavailable)' end
    return changed and 'Alliance skins updated' or 'Alliance skins are current'
end

-- Only a published snapshot is visible here. Polling remains independent of
-- the live connection so a silent network failure cannot freeze the roster.
local stream,next_poll,reconnect_at,backoff=nil,0,0,5
local function watch_skins(now)
    if not Http.watch or now<next_poll then return end
    next_poll=now+0.25
    if not stream then
        if now<reconnect_at or sampGetGamestate()~=3 then return end
        local ok,connection=pcall(Http.watch,skin_base..'skins/live')
        if ok then stream=connection end
    end
    if stream then
        local ok,data,done=pcall(stream.poll)
        if ok and data then
            local m=json.decode(data)
            if valid_manifest(m) then
                local status=apply_skins(m,m.html)
                if status then
                    U.skins_status=status
                    next_skins_at=now+skin_interval
                    backoff=5
                end
            end
        end
        if ok and not done then return end
        if not ok then pcall(stream.stop) end
        stream=nil
    end
    reconnect_at=now+backoff
    backoff=math.min(120,backoff*2)
end

function U.check_skins(manual)
    if U.skins_busy or U.busy then return end
    U.skins_busy=true
    local before=U.alliance.version
    local fallback='Website unavailable - using the last available alliance skin list'
    local function finish(status)
        U.skins_status=status
        U.skins_busy=false
        if manual then msg(status) end
    end
    local function check_feed(feed,unavailable)
        request(feed..'skins/latest.json',15,function(res)
            local m=res.status_code==200 and json.decode(res.text)
            if not valid_manifest(m) or m.version<U.alliance.version then return unavailable() end
            if m.version==U.alliance.version and U.alliance.date and cached_hash==m.sha256 then
                return finish(feed==skin_base and 'Alliance skins are current' or fallback)
            end
            request(feed..m.path,15,function(page)
                local status=page.status_code==200 and apply_skins(m,page.text)
                if not status then return unavailable() end
                finish(feed==skin_base and status or fallback)
            end,unavailable)
        end,unavailable)
    end
    check_feed(skin_base,function()
        if U.alliance.version>before then return finish(U.skins_status) end
        check_feed(base,function() finish(U.alliance.version>before and U.skins_status or fallback) end)
    end)
end
local Package=require('src.core.Package')
local backup='config/Leone Menu/LeoneMenu.previous.lua'
local function failed(reason)
    U.busy=false
    U.pending=nil
    U.status=reason..' Current version kept.'
    msg(U.status)
end

-- Inspect the verified build's generated footer as data. Never execute a
-- candidate to find out what libraries it requires.
local function requirements(text,m)
    local count=text:match('\npackage_check%.count=(%d+)\n')
    local list,v,hash=text:match('\nlocal ready, mismatch = package_check%.check%({\n(.-)}%)\nif not ready then\n    package_check%.recover%("([^"]+)", "(%x+)", mismatch%)')
    if not list or v~=m.version or hash~=m.package or tonumber(count)~=m.files
        or not text:find('script_version("'..v..'")',1,true) then return end
    local files,n={},0
    for line in list:gmatch('[^\n]+') do
        local name,digest=line:match('^    %["([^"]+)"%] = "(%x+)",$')
        if not name or files[name] or #digest~=64 or name:find('..',1,true) or name:find('[:\\]')
            or not (name:match('^lib/') or name:match('^resource/')) then return end
        files[name]=digest;n=n+1
    end
    if n==m.files then return files end
end

local function download(m)
    U.status='Downloading version '..m.version
    request(menu_url,30,function(res)
        U.busy=false
        if res.status_code~=200 or U.sha256(res.text)~=m.sha256:lower() then return failed('Update verification failed.') end
        if not res.text:match('^%-%- LEONE_MENU_BUNDLE\n') or not loadstring(res.text,'@LeoneMenu-update') then
            return failed('Invalid update.')
        end
        local files=requirements(res.text,m)
        if not files then return failed('Update package information is inconsistent.') end
        local ok,path=Package.check(files)
        if not ok then
            print('[Leone Menu] Update needs a different file: '..path)
            failed('A required file differs. Install the latest RAR from GitHub.')
            sampAddChatMessage('https://github.com/Garries420/LeoneMenu/releases/latest',-1)
            return
        end
        U.pending={version=m.version,text=res.text}
        U.status='Verified '..m.version..'. Preparing to reload Leone Menu.'
    end,function() failed('Update download failed.') end)
end

function U.cancel(reason)
    failed(reason)
end

-- Called once from main(), after saving settings and yielding out of the UI.
function U.install(points,turfs,vehicle)
    local update=U.pending
    local target=thisScript().path
    local old=Config.read(target)
    if not old or not Config.write(backup,old) then return failed('Could not back up Leone Menu.') end
    if not require('src.core.UpdateHandoff').prepare(U.version,update.version,points,turfs,vehicle) then
        return failed('Could not save update state.')
    end
    if not Config.write(target,update.text) then return failed('Could not replace Leone Menu.') end
    U.pending=nil
    return old
end

function U.check_menu(manual)
    if U.busy or U.skins_busy or U.pending then return end
    U.busy=true;U.status='Checking for updates...'
    request(base..'leone-update-v2.json',20,function(res)
        local m=res.status_code==200 and json.decode(res.text)
        if res.status_code==404 then
            U.status='Menu updates are waiting for the GitHub feed';U.busy=false
        elseif type(m)~='table' or type(m.version)~='string' or not m.version:match('^%d+%.%d+%.%d+$')
            or type(m.sha256)~='string' or not m.sha256:match('^%x+$') or #m.sha256~=64 or m.url~=menu_url then
            U.status='Could not verify the update feed; keeping '..U.version;U.busy=false
        elseif not R.newer(m.version,U.version) then U.status='Leone Menu is up to date ('..U.version..')';U.busy=false
        elseif type(m.files)~='number' or m.files<1 or m.files%1~=0 or type(Package.count)~='number'
            or type(m.package)~='string' or #m.package~=64 or not m.package:match('^%x+$') then
            return failed('Missing package information.')
        elseif m.files>Package.count then
            U.busy=false
            U.status='Leone Menu '..m.version..' needs additional files from GitHub.'
            require('src.ui.MainWindow'):hide()
            Package.prompt(m.version,false)
        else download(m) end
        if manual then msg(U.status) end
    end,function() U.status='Could not check updates; menu works offline';U.busy=false end)
end
function U.start(resumed)
    if resumed then startup_checked=true end
    local bundled=Config.read('resource/Leone Menu/alliance-skins.html')
    local fallback=bundled and R.alliance(bundled)
    if fallback and fallback.version>=U.alliance.version then U.alliance=fallback end
    local saved=Config.read(cache)
    local parsed=saved and R.alliance(saved)
    if parsed and parsed.version>=U.alliance.version then
        U.alliance=parsed
        if parsed.date and parsed.roster then cached_hash=U.sha256(saved) end
        U.skins_status='Using saved alliance skins'
    end
    if Http.watch then
        addEventHandler('onScriptTerminate',function(scr)
            if scr==thisScript() and stream then stream.stop();stream=nil end
        end)
    end
end

function U.request_check()
    if U.busy or U.pending then return end
    manual_queued=true
    if not startup_checked then U.status='Update check queued until startup finishes' end
end

function U.tick(ready)
    watch_skins(os.clock())
    if not ready then return end
    if http_request and http_request:poll() then http_request=nil end
    if completed then
        local handle=completed
        completed=nil
        handle()
    end
    if U.busy or U.skins_busy then return end
    if U.pending then return end
    local now=os.clock()
    if not startup_checked or manual_queued then
        if not startup_checked then print('[Leone Menu] Startup notice finished. Checking for updates.') end
        startup_checked=true
        manual_skins=manual_queued
        manual_queued=false
        if manual_skins then next_skins_at=now end
        U.check_menu(manual_skins)
    elseif manual_skins or now>=next_skins_at then
        next_skins_at=now+skin_interval
        U.check_skins(manual_skins)
        manual_skins=false
    end
end
return U

end

package.preload['src.core.VestRules'] = function()
local R=require('src.core.Rules')
local shared=require('src.shared')
local V={}
local registered,hospital,accept_after=nil,false,0
local small_markets={
    {-2967.8250,4413.9414,2525.0916},
    {-2967.7144,4413.8823,2525.0916},
    {-2967.6121,4413.9956,2525.0916},
    {-2967.7554,4414.0405,2525.0916},
}

function V.in_market(x,y,z)
    if R.in_maximus_club(x,y,z) then return true end
    for _,p in ipairs(small_markets) do
        if math.abs(z-p[3])<=12 and (x-p[1])^2+(y-p[2])^2<=36^2 then return true end
    end
    return false
end

local function available()
    return not hospital and doesCharExist(PLAYER_PED) and sampIsLocalPlayerSpawned()
        and not (isCharDead and isCharDead(PLAYER_PED))
        and not isCharPlayingAnim(PLAYER_PED,'KILL_Knife_Ped_Die')
end

function V.can_offer(aimed)
    if not available() then return false end
    if aimed then return true end
    local x,y,z=getCharCoordinates(PLAYER_PED)
    return not V.in_market(x,y,z)
end

function V.can_accept()
    return os.clock()>=accept_after and V.can_offer(false)
end

function V.register()
    if registered==shared.event_handler then return end
    registered=shared.event_handler
    hospital=false;accept_after=0
    local function admitted()
        hospital=true;accept_after=0
        shared.event_handler:process('HOSPITAL_ADMITTED')
    end
    shared.event_handler:register('LOCAL_DEATH',function()return true end,function()
        -- Clear old offers immediately. Hospital admission is confirmed by HZG's chat.
        shared.event_handler:process('HOSPITAL_ADMITTED')
    end)
    shared.event_handler:register('SERVER_MESSAGE',function(_,text)return {R.trim(R.strip(text))}end,function(text)
        if text=='You fell unconscious, you were immediately sent to the hospital.'
            or text=='You gave up hope and fell unconscious, you were immediately sent to the hospital.'
            or text=='Before you are discharged, hospital staff will confiscate your weapons.' then
            admitted()
        elseif text:match('^Your hospital bill comes to %$[%d,]+%. Have a nice day!$') then
            hospital=false
            local point=require('src.components.Points'):get_active_point()
            local turf=require('src.components.Turfs'):get_active_turf()
            local fighting=not point.refresh_timer:is_paused() or not turf.refresh_timer:is_paused()
            accept_after=fighting and os.clock()+15 or 0
        end
    end)
end
return V

end

package.preload['src.main'] = function()
-- Module: F:\2025\EDrive\dev\luapack\src\main.lua

__luapack_timestamp = __luapack_timestamp

script_name("Leone Menu")
script_version("1.2.9")
script_authors("Kev", "Futurestunt", "Garry")

local bit = require("bit")
local fa = require("fAwesome7")
local ffi = require("ffi")
local imgui = require("upmimgui")
local sampev = require("samp.events")
imgui.SetDpiScalingMode(3)
require('src.ui.RendererRecovery')(imgui)

require("src.ui.Widgets")
local shared = require("src.shared")
local ChatDedup = require("src.components.ChatDedup")
local CaptureRequests = require("src.core.CaptureRequests")

local SCRIPT_TAG = '{1E3348}[Leone Menu] {FFFFFF}'
local SCRIPT_COLOR = 0xFF1E3348

local CAMERA_MODES = {
    SNIPER = 0x7,
    ROCKETLAUNCHER = 0x8,
    ROCKETLAUNCHER_HS = 0x33,
    AIMWEAPON = 0x35,
    CAMERA = 0x2E
}

local CURSOR_SHOWING = 0x00000001

ffi.cdef [[
    typedef struct {
        long x;
        long y;
    } POINT;

    typedef struct {
        unsigned int cbSize;
        unsigned int flags;
        void* hCursor;
        POINT ptScreenPos;
    } CURSORINFO;

    int GetCursorInfo(CURSORINFO* pci);
]]

local registered_commands = {}
local _commands_state = {
    is_cmd_self_sent = {},
    is_script_sending_command = {},
}
local loading_draw, loading_since
local function track_loading(id, text)
    if text == "~r~Objects loading..." then
        if id ~= loading_draw then
            loading_since = os.clock()
        end
        loading_draw = id
    elseif text == "~g~Objects loaded!" or id == loading_draw then
        loading_draw, loading_since = nil, nil
    end
end

-- A lost textdraw update must not strand the server list requests forever.
local function wait_for_objects()
    return loading_draw ~= nil and os.clock() - loading_since < 15
end

string.trim = string.trim or function(s)
    return s:match("^%s*(.-)%s*$")
end

function table.contains(tbl, value)
    if type(tbl) ~= "table" then
        return false
    end

    for i = 1, #tbl do
        if tbl[i] == value then
            return true
        end
    end
    return false
end

function table.remove_value(tbl, value)
    if type(tbl) ~= "table" then
        return false
    end

    for i = 1, #tbl do
        if tbl[i] == value then
            table.remove(tbl, i)
            return true
        end
    end
    return false
end

function is_within_distance_3d(x1, y1, z1, x2, y2, z2, max_distance)
    local dx = x1 - x2
    local dy = y1 - y2
    local dz = z1 - z2
    return (dx * dx + dy * dy + dz * dz) <= (max_distance * max_distance)
end

function is_cursor_active()

    local ci = ffi.new("CURSORINFO[1]")
    ci[0].cbSize = ffi.sizeof(ci[0])

    local result = ffi.C.GetCursorInfo(ci)
    if result == 0 then
        return false
    end

    return bit.band(ci[0].flags, CURSOR_SHOWING) ~= 0 or sampIsCursorActive()
end

function pass_render_checks()
    return sampGetGamestate() == 3 and
        not (sampGetChatDisplayMode() == 0 or
            sampIsScoreboardOpen() or
            isSampfuncsConsoleActive() or
            isPauseMenuActive())
end

function is_aiming(scoped_only)
    local camera_mode_id = readMemory(0xB6F1A8, 1, false)

    local is_scope_mode = camera_mode_id == CAMERA_MODES.SNIPER or
        camera_mode_id == CAMERA_MODES.ROCKETLAUNCHER or
        camera_mode_id == CAMERA_MODES.ROCKETLAUNCHER_HS

    local is_aim_mode = is_scope_mode or
        camera_mode_id == CAMERA_MODES.AIMWEAPON or
        camera_mode_id == CAMERA_MODES.CAMERA

    if scoped_only then
        return is_scope_mode
    end

    return is_aim_mode
end

function msg(...)
    local values={...};for i,v in ipairs(values) do values[i]=tostring(v) end
    local message=table.concat(values,' ')
    message=message:gsub('{(%x%x%x%x%x%x)}',function(c)
        c=c:upper();return ({FFFFFF=true,['00FF00']=true,['6DFB6D']=true,['33CCFF']=true,['FF0000']=true,['FF4444']=true})[c] and ('{'..c..'}') or '{1E3348}'
    end)
    sampAddChatMessage(SCRIPT_TAG .. message, SCRIPT_COLOR)
end

local originalSampRegisterChatCommand = sampRegisterChatCommand

function sampRegisterChatCommand(command, callback)
    registered_commands["/" .. command] = callback
    originalSampRegisterChatCommand(command, callback)
end

function send_user_command(text)
    local cmd,args=text:match('^/(%S+)%s*(.*)$')
    local callback=cmd and registered_commands['/'..cmd:lower()]
    if callback then callback(args or '') else sampSendChat(text) end
end

function get_registered_commands()
    return registered_commands
end

local function send_hidden_now(command, args)
    local cmd_key = "/" .. command
    args = args or ""

    local full_cmd = args ~= "" and (cmd_key .. " " .. args) or cmd_key

    _commands_state.is_script_sending_command[cmd_key] = true
    sampSendChat(full_cmd)
end

function samp_send_hidden_command(command, args)
    if (not args or args == "") and CaptureRequests.enqueue(command) then return end
    CaptureRequests.other_send()
    send_hidden_now(command, args)
end

function is_command_self_sent(command)
    local cmd_key = "/" .. command
    return _commands_state.is_cmd_self_sent[cmd_key] or false
end

local function setup_directories()
    local base_dir = getWorkingDirectory() .. '\\config'
    local sputnik_dir = base_dir .. '\\Leone Menu'

    if not doesDirectoryExist(base_dir) then
        createDirectory(base_dir)
    end
    if not doesDirectoryExist(sputnik_dir) then
        createDirectory(sputnik_dir)
    end
end

local AcceptVest = require("src.components.AcceptVest")
local AutoVest = require("src.components.AutoVest")
local Backup = require("src.components.Backup")
local Equipment = require("src.components.Equipment")
local Find = require("src.components.Find")
local Fixes = require("src.components.Fixes")
local Keybinds = require("src.components.Keybinds")
local Lawyer = require("src.components.Lawyer")
local Misc = require("src.components.Misc")
local PedCounter = require("src.components.PedCounter")
local Phone = require("src.components.Phone")
local Points = require("src.components.Points")
local Turfs = require("src.components.Turfs")

local AcceptVestOverlay = require("src.overlays.AcceptVest")
local AutoVestOverlay = require("src.overlays.AutoVest")
local BackupOverlay = require("src.overlays.Backup")
local PedCounterOverlay = require("src.overlays.PedCounter")
local PointsOverlay = require("src.overlays.Points")
local TurfsOverlay = require("src.overlays.Turfs")

local Home = require("src.components.Home")
local Extras = require("src.components.Extras")
local Capture = require("src.components.Capture")

local components = {
    { component = Home },
    { component = Extras },
    { component = Capture },
    { component = AcceptVest,    overlay = AcceptVestOverlay },
    { component = AutoVest,      overlay = AutoVestOverlay },
    { component = Backup,        overlay = BackupOverlay },
    { component = Equipment,     overlay = nil },
    { component = Find,          overlay = nil },
    { component = Fixes,         overlay = nil },
    { component = Keybinds,      overlay = nil },
    { component = Lawyer },
    { component = Misc,          overlay = nil },
    { component = PedCounter,    overlay = PedCounterOverlay },
    { component = Phone,         overlay = nil },
    { component = Points,        overlay = PointsOverlay },
    { component = Turfs,         overlay = TurfsOverlay },
}

local function initialize_components()
    local ok=true
    for _, pair in ipairs(components) do
        local component = pair.component
        local overlay = pair.overlay

        if component and component.register then
            local success, err = pcall(function()
                component:register()
            end)
            if not success then
                ok=false
                msg("Failed to initialize component:", err)
            end
        end

        if overlay and overlay.create then
            local success, err = pcall(function()
                overlay.create()
            end)
            if not success then
                ok=false
                msg("Failed to initialize overlay:", err)
            end
        end
    end
    return ok
end

local function process_player_tick()

    if not doesCharExist(PLAYER_PED) then
        return
    end

    local x, y, z = getCharCoordinates(PLAYER_PED)
    local is_on_foot = not isCharInAnyCar(PLAYER_PED)

    shared.event_handler:process("PED_TICK", x, y, z)

    if is_on_foot then
        shared.event_handler:process("PED_TICK_ON_FOOT", x, y, z)
    else
        local vehicle_handle = storeCarCharIsInNoSave(PLAYER_PED)
        local is_driver = (getDriverOfCar(vehicle_handle) == PLAYER_PED)
        shared.event_handler:process("PED_TICK_IN_CAR", x, y, z, vehicle_handle, is_driver)
    end
end

function sampev.onServerMessage(color, text)
    if CaptureRequests.message(text)==false then return false end
    local result=shared.event_handler:process("SERVER_MESSAGE",color,text)
    return ChatDedup.server(color,text,result)
end

function sampev.onInitGame()
    loading_draw, loading_since = nil, nil
    _commands_state.is_cmd_self_sent, _commands_state.is_script_sending_command = {}, {}
    CaptureRequests.connect()
    shared.event_handler:process('SERVER_CONNECTED')
end

function sampev.onSetPlayerWantedLevel(level)
    shared.event_handler:process('SET_PLAYER_WANTED_LEVEL',level)
end

function sampev.onConnectionRejected(reason)
    shared.event_handler:process('CONNECTION_REJECTED',reason)
end

function sampev.onChatMessage(id,text)
    return ChatDedup.player(id,text)
end

function sampev.onSendDeathNotification(reason,killer)
    return shared.event_handler:process('LOCAL_DEATH',reason,killer)
end

function sampev.onSendTakeDamage(player,damage,weapon,bodypart)
    return shared.event_handler:process('LOCAL_DAMAGE',player,damage,weapon,bodypart)
end

function sampev.onEditAttachedObject(index)
    return shared.event_handler:process("EDIT_ATTACHED_OBJECT", index)
end

function sampev.onSendDialogResponse(id, button, list, input)
    return shared.event_handler:process('SEND_DIALOG_RESPONSE',id,button,list,input)
end

function sampev.onShowDialog(id, style, title, button1, button2, text)
    CaptureRequests.dialog(title)
    return shared.event_handler:process("SHOW_DIALOG", id, style, title, button1, button2, text)
end

function sampev.onShowTextDraw(id, data)
    track_loading(id, data.text)
    return shared.event_handler:process("SHOW_TEXTDRAW", id, data)
end

function sampev.onToggleSelectTextDraw(state, hovercolor)
    return shared.event_handler:process("TOGGLE_SELECT_TEXTDRAW", state, hovercolor)
end

function sampev.onTextDrawHide(id)
    track_loading(id, nil)
    return shared.event_handler:process('HIDE_TEXTDRAW',id)
end

function sampev.onTextDrawSetString(id,text)
    track_loading(id, text)
    return shared.event_handler:process('TEXTDRAW_SET_STRING',id,text)
end

function sampev.onCreate3DText(id, color, position, distance, testLOS, attachedPlayerId, attachedVehicleId, text)
    return shared.event_handler:process("CREATE_3D_TEXT", id, color, position, distance, testLOS, attachedPlayerId,
        attachedVehicleId, text)
end

function sampev.onDisplayGameText(style, time, text)
    return shared.event_handler:process("DISPLAY_GAME_TEXT", style, time, text)
end

function sampev.onPlayerJoin(player_id, color, is_npc, nick)
    return shared.event_handler:process("PLAYER_JOIN", player_id, color, is_npc, nick)
end

function sampev.onPlayerQuit(player_id, reason)
    return shared.event_handler:process("PLAYER_QUIT", player_id, reason)
end

function sampev.onPlayerStreamIn(player_id, team, model, position, rotation, color, fighting_style)
    return shared.event_handler:process("PLAYER_STREAM_IN", player_id, team, model, position, rotation, color,
        fighting_style)
end

function sampev.onPlayerStreamOut(player_id)
    return shared.event_handler:process("PLAYER_STREAM_OUT", player_id)
end

function sampev.onSetPlayerAttachedObject(player_id, index, create, object)
    return shared.event_handler:process("SET_PLAYER_ATTACHED_OBJECT", player_id, index, create, object)
end

function sampev.onGangZoneFlash(zoneid, color)
    return shared.event_handler:process("GANG_ZONE_FLASH", zoneid, color)
end

function sampev.onGangZoneStopFlash(zoneid)
    return shared.event_handler:process("GANG_ZONE_STOP_FLASH", zoneid)
end

function sampev.onSendEnterVehicle(vehicleid, passenger)
    return shared.event_handler:process("SEND_ENTER_VEHICLE", vehicleid, passenger)
end

function sampev.onSendChat()
    CaptureRequests.other_send()
end

function sampev.onSendCommand(cmd)
    local cmd_name = cmd:match("^(%/%S*)")
    if not cmd_name then return end
    local is_script_sent = _commands_state.is_script_sending_command[cmd_name] == true

    if is_script_sent then
        _commands_state.is_cmd_self_sent[cmd_name] = false
        _commands_state.is_script_sending_command[cmd_name] = nil
    else
        _commands_state.is_cmd_self_sent[cmd_name] = true
    end

    -- Backup calls do not depend on streamed objects and must not wait for them.
    local immediate_backup=cmd_name=='/pr' or cmd_name=='/fbackup' or cmd_name=='/nobackup'
    local name=cmd_name:sub(2):lower()
    local lookup = is_script_sent and CaptureRequests.is_lookup(name)
    local ready_lookup = lookup and (not wait_for_objects() or CaptureRequests.ready_during_load(name))
    if loading_draw and not immediate_backup and not ready_lookup then
        lua_thread.create(function()

            while loading_draw do
                wait(100)
            end

            if is_script_sent then
                _commands_state.is_script_sending_command[cmd_name] = true
            end

            if shared.event_handler:process("SEND_COMMAND", cmd) then
                sampSendChat(cmd)
            end
        end)
        return false
    end

    local result=shared.event_handler:process("SEND_COMMAND", cmd)
    if result~=false and not is_script_sent then CaptureRequests.other_send(name) end
    return result
end

function imgui.DarkTheme()
    imgui.SwitchContext()
    local style = imgui.GetStyle()
    local c = imgui.Col

    local function rgba(r, g, b, a)
        return imgui.ImVec4(r / 255, g / 255, b / 255, a / 255)
    end

    local spacing = {
        xs = 4.0,
        sm = 8.0,
        md = 16.0,
        lg = 24.0,
        xl = 32.0
    }

    style.WindowRounding = 12.0
    style.WindowBorderSize = 0.0
    style.WindowTitleAlign = imgui.ImVec2(0.0, 0.5)
    style.WindowPadding = imgui.ImVec2(spacing.sm, spacing.sm)
    style.WindowMinSize = imgui.ImVec2(320.0, 240.0)

    style.FrameRounding = 8.0
    style.FrameBorderSize = 1.0
    style.FramePadding = imgui.ImVec2(spacing.sm, spacing.sm)
    style.ItemSpacing = imgui.ImVec2(spacing.sm, spacing.sm)
    style.ItemInnerSpacing = imgui.ImVec2(spacing.xs, spacing.xs)
    style.IndentSpacing = spacing.lg

    style.ScrollbarSize = 12.0
    style.ScrollbarRounding = 6.0

    style.GrabRounding = 8.0
    style.GrabMinSize = 14.0
    style.ChildRounding = 8.0
    style.ChildBorderSize = 1.0
    style.PopupRounding = 12.0
    style.PopupBorderSize = 1.0
    style.TabRounding = 8.0
    style.TabBorderSize = 0.0
    style.CellPadding = imgui.ImVec2(spacing.sm, spacing.xs)
    style.ButtonTextAlign = imgui.ImVec2(0.5, 0.5)
    style.SelectableTextAlign = imgui.ImVec2(0.0, 0.5)

    local surface = rgba(16, 16, 20, 255)
    local surface_variant = rgba(28, 27, 31, 128)
    local surface_container = rgba(25, 25, 29, 140)
    local surface_bright = rgba(40, 40, 44, 160)

    local primary = rgba(30, 51, 72, 255)
    local primary_container = rgba(30, 51, 72, 255)

    local secondary = rgba(30, 51, 72, 255)

    local outline = rgba(147, 143, 153, 76)
    local outline_variant = rgba(73, 69, 79, 102)

    local on_surface = rgba(230, 225, 229, 255)
    local on_surface_variant = rgba(202, 196, 208, 255)
    local on_surface_disabled = rgba(202, 196, 208, 97)

    local primary_hover = rgba(30, 51, 72, 210)
    local primary_pressed = rgba(30, 51, 72, 170)
    local surface_hover = rgba(230, 225, 229, 15)
    local surface_pressed = rgba(230, 225, 229, 25)

    style.Colors[c.Text] = on_surface
    style.Colors[c.TextDisabled] = on_surface_disabled
    style.Colors[c.WindowBg] = surface
    style.Colors[c.ChildBg] = surface_variant
    style.Colors[c.PopupBg] = surface
    style.Colors[c.Border] = outline
    style.Colors[c.BorderShadow] = rgba(0, 0, 0, 0)

    style.Colors[c.FrameBg] = surface_variant
    style.Colors[c.FrameBgHovered] = primary_hover
    style.Colors[c.FrameBgActive] = primary_container

    style.Colors[c.TitleBg] = surface
    style.Colors[c.TitleBgActive] = surface_container
    style.Colors[c.TitleBgCollapsed] = surface_variant

    style.Colors[c.MenuBarBg] = surface_variant

    style.Colors[c.ScrollbarBg] = surface
    style.Colors[c.ScrollbarGrab] = surface_bright
    style.Colors[c.ScrollbarGrabHovered] = outline
    style.Colors[c.ScrollbarGrabActive] = on_surface_variant

    style.Colors[c.CheckMark] = primary
    style.Colors[c.SliderGrab] = primary
    style.Colors[c.SliderGrabActive] = primary_pressed

    style.Colors[c.Button] = primary_container
    style.Colors[c.ButtonHovered] = primary_hover
    style.Colors[c.ButtonActive] = primary_pressed

    style.Colors[c.Header] = surface_container
    style.Colors[c.HeaderHovered] = primary_hover
    style.Colors[c.HeaderActive] = primary_pressed

    style.Colors[c.Separator] = outline_variant
    style.Colors[c.SeparatorHovered] = primary_hover
    style.Colors[c.SeparatorActive] = primary

    style.Colors[c.ResizeGrip] = rgba(0, 0, 0, 0)
    style.Colors[c.ResizeGripHovered] = primary_hover
    style.Colors[c.ResizeGripActive] = primary

    style.Colors[c.Tab] = surface_variant
    style.Colors[c.TabHovered] = surface_hover
    style.Colors[c.TabSelected] = primary_container
    style.Colors[c.TabSelectedOverline] = primary
    style.Colors[c.TabDimmed] = surface_variant
    style.Colors[c.TabDimmedSelected] = surface_container

    style.Colors[c.PlotLines] = secondary
    style.Colors[c.PlotLinesHovered] = primary
    style.Colors[c.PlotHistogram] = primary
    style.Colors[c.PlotHistogramHovered] = primary_hover

    style.Colors[c.TableHeaderBg] = surface_container
    style.Colors[c.TableBorderStrong] = outline
    style.Colors[c.TableBorderLight] = outline_variant
    style.Colors[c.TableRowBg] = rgba(0, 0, 0, 0)
    style.Colors[c.TableRowBgAlt] = surface_hover

    style.Colors[c.TextSelectedBg] = primary_pressed
    style.Colors[c.DragDropTarget] = primary_hover

    style.Colors[c.NavCursor] = primary
    style.Colors[c.NavWindowingHighlight] = primary_hover
    style.Colors[c.NavWindowingDimBg] = rgba(0, 0, 0, 128)
    style.Colors[c.ModalWindowDimBg] = rgba(0, 0, 0, 102)
end

imgui.OnInitialize(function()

    local font = Misc:get_config().font
    if font.path == "" then
        font.path = getFolderPath(0x14) .. "\\calibri.ttf"
    else

        if not doesFileExist(font.path) then
            font.path = getFolderPath(0x14) .. "\\calibri.ttf"
        end
    end

    local reference_height = 1440.0
    local res_x, res_y = getScreenResolution()
    local font_size = 18.0 * (res_y / reference_height)

    font_size = math.max(12, math.min(font_size, 18))

    imgui.GetIO().IniFilename = nil
    imgui.DarkTheme()

    imgui.GetIO().Fonts:Clear()
    imgui.GetIO().FontDefault = imgui.GetIO().Fonts:AddFontFromFileTTF(font.path, font_size)

    local icon_config = imgui.ImFontConfig()
    icon_config.MergeMode = true
    imgui.GetIO().Fonts:AddFontFromMemoryCompressedBase85TTF(fa.get_font_data_base85('solid'), font_size, icon_config)
end)

local saved_for_reload=false
function save_config()
    if saved_for_reload then return true end
    local saved=true
    for _, pair in ipairs(components) do
        local component = pair.component

        if component and component.save_config then
            local ok, result, err = pcall(component.save_config, component)
            if not ok or result==false then
                saved=false
                print('Failed to save component config:', ok and err or result)
            end
        end
    end
    return saved
end

function main()
    while not isSampAvailable() do
        wait(0)
    end

    setup_directories()
    local Updates=require("src.core.Updates")
    local handoff=require("src.core.UpdateHandoff")
    shared.update_session=handoff.resume(Updates.version)
    local initialized=initialize_components()
    require("src.ui.Dialogs").start()

    shared.event_handler:process("onScriptInit")

    Extras:loaded(AutoVest.announce_mode)
    Updates.start(shared.update_session)
    if not shared.update_session then msg("Leone Menu loaded. Use {1E3348}/leone{FFFFFF}.") end
    if initialized then handoff.announce(Updates.version) end
    shared.update_session=nil

    local last_save=os.time()
    while true do
        local ready=Extras:can_update()
        if Home.update_check_requested then
            Home.update_check_requested=false
            Updates.request_check()
        end
        Updates.tick(ready)
        if (Home.reload_requested or Updates.pending) and ready and not Updates.busy and not Updates.skins_busy then
            Home.reload_requested=false
            local updating=Updates.pending~=nil
            if not save_config() then
                last_save=os.time()
                if updating then Updates.cancel('Could not save settings.')
                else msg('Could not save settings. Reload canceled.') end
            else
                local menu=require('src.ui.MainWindow')
                menu:hide(false)
                wait(0)
                if not Extras:can_update() or menu:is_open() then
                    Home.reload_requested=true
                else
                    local original
                    if updating then
                        local ok,result=pcall(function()
                            return Updates.install(Points:update_snapshot(),Turfs:update_snapshot(),
                                require('src.components.Vehicles'):startup_state())
                        end)
                        if ok then original=result
                        else
                            print('[Leone Menu] Update installation failed: '..tostring(result))
                            Updates.cancel('Installation failed.')
                        end
                    end
                    if not updating or original then
                        saved_for_reload=true
                        local ok,result=pcall(function()
                            Extras:stop_startup_audio()
                            imgui.ShutdownRenderer()
                            return thisScript():reload()
                        end)
                        if ok and result~=false then return end
                        saved_for_reload=false
                        print('[Leone Menu] Live reload did not complete: '..tostring(result))
                        if original then
                            if require('src.core.Config').write(thisScript().path,original) then
                                Updates.cancel('Reload failed.')
                            else
                                msg('Reload failed. Close GTA and restore LeoneMenu.previous.lua.')
                            end
                        else msg('Could not reload Leone Menu. Restart GTA to reload it.') end
                    end
                end
            end
        end
        if os.time()-last_save>=30 then save_config();last_save=os.time() end
        shared.hotkey_manager:update()
        process_player_tick()
        CaptureRequests.tick(send_hidden_now,wait_for_objects())
        wait(0)
    end
end

end

package.preload['src.overlays.AcceptVest'] = function()
local C=require('src.components.AcceptVest')
local Overlay=require('src.ui.Overlay')
local fa=require('fAwesome7')
local Layout=require('src.ui.CaptureLayout')
local Realign=require('src.utils.ElementRealigner')
local function create()
    local cfg=C:get_overlay_config()
    local overlay=Overlay.new(cfg,function()return Realign:is_preview('vesting') or (cfg.display[0] and C:get_pending_offer()~=nil) end,function(self)
        local p=C:get_pending_offer()
        if not p and Realign:is_preview('vesting') then p={name='Preview_Player',id=42,price=200} end
        if not p then return end
        local id=p.id and tostring(p.id) or '?'
        self:TextRGB(string.format('{FFFFFF}%s Offered by: {5CCCE6}%s (%s) [$%d]',fa('SHIELD'),p.name:gsub('_',' '),id,p.price))
    end)
    overlay.prepare_layout=Layout.position_vest
    overlay.allowed_colors={['5CCCE6']=true}
    Layout.bind('vest_by',overlay)
end
return {create=create}

end

package.preload['src.overlays.AutoVest'] = function()
local C=require('src.components.AutoVest')
local Overlay=require('src.ui.Overlay')
local fa=require('fAwesome7')
local Layout=require('src.ui.CaptureLayout')
local Realign=require('src.utils.ElementRealigner')
local function create()
    local cfg=C:get_overlay_config()
    local function cooldown_seconds()
        local seconds=C:get_cooldown_remaining()
        if seconds==0 and Realign:is_preview('vesting') then return 3 end
        return seconds
    end
    local overlay=Overlay.new(cfg,function() return Realign:is_preview('vesting') or (cfg.display[0] and C:get_pending_offer()~=nil) end,function(self)
        local p=C:get_pending_offer()
        if not p and Realign:is_preview('vesting') then p={name='Preview_Player',id=21,price=200} end
        if not p then return end
        local id=p.id and tostring(p.id) or '?'
        self:TextRGB(string.format('{FFFFFF}%s Offered to: {5CCCE6}%s (%s) [$%d]',fa('SHIELD'),p.name:gsub('_',' '),id,p.price))
    end)
    overlay.allowed_colors={['5CCCE6']=true}
    Layout.bind('vest_to',overlay)

    local cooldown=Overlay.new(cfg,function()
        return (cfg.display[0] or Realign:is_preview('vesting')) and cooldown_seconds()>0
    end,function(self)
        local seconds=cooldown_seconds()
        if seconds>0 then self:TextRGB(('{FFFFFF}%s CD: {28DC40}%ds'):format(fa('CLOCK'),seconds)) end
    end)
    cooldown.prepare_layout=Layout.position_vest_cooldown
    cooldown.allowed_colors={['28DC40']=true}
    Layout.bind('vest_cooldown',cooldown)
end
return {create=create}

end

package.preload['src.overlays.Backup'] = function()
-- Module: F:\2025\EDrive\dev\luapack\src\overlays\Backup.lua

local bit = require("bit")
local Backup = require("src.components.Backup")
local Overlay = require("src.ui.Overlay")
local Player = require("src.utils.Player")

local function create()
    local cfg = Backup:get_overlay_config()

    local overlay=Overlay.new(
        cfg,
        function()

            if not cfg.display[0] then
                return false
            end

            if Player:is_on_admin_duty() then
                return false
            end

            return true
        end,
        function(self)
            local backup_requests = {}

            for player_id = 0, sampGetMaxPlayerId(false) do
                if sampIsPlayerConnected(player_id) then
                    if Backup:is_requesting(player_id) then
                        table.insert(backup_requests, player_id)
                    end
                end
            end

            if #backup_requests == 0 then
                self:TextRGB("No backups active")
                return
            end

            for _, player_id in ipairs(backup_requests) do
                local name = sampGetPlayerNickname(player_id)
                self:TextRGB(string.format("{FFFF00}%s (%d)", name, player_id))
            end
        end
    )
    overlay.allowed_colors={["FFFF00"]=true}
end

return {
    create = create
}

end

package.preload['src.overlays.PedCounter'] = function()
-- Module: F:\2025\EDrive\dev\luapack\src\overlays\PedCounter.lua

local Overlay = require("src.ui.Overlay")
local PedCounter = require("src.components.PedCounter")

local function color_byte(value)
    return math.floor(math.max(0, math.min(1, value)) * 255 + 0.5)
end

local function color_tag(color)
    return ("{%02X%02X%02X%02X}"):format(color_byte(color[0]), color_byte(color[1]), color_byte(color[2]), color_byte(color[3]))
end

local function create()
    local cfg = PedCounter:get_overlay_config()

    Overlay.new(
        cfg,
        function()
            if not cfg.display[0] then
                return false
            end

            if not cfg.display_outside_interiors[0] and getActiveInterior() == 0 then
                return false
            end

            return true
        end,
        function(self)
            local number_color = cfg.sync_text_colors[0] and cfg.label_color or cfg.number_color
            self:TextRGB(color_tag(cfg.label_color) .. "PEDS: " .. color_tag(number_color) .. PedCounter:get_active_slots())
        end
    )
end

return {
    create = create
}

end

package.preload['src.overlays.Points'] = function()
-- Appearance change only: Sputnik's minute values and render-time refresh are retained.
local C=require('src.components.Points')
local Overlay=require('src.ui.Overlay')
local fa=require('fAwesome7')
local Layout=require('src.ui.CaptureLayout')
local Realign=require('src.utils.ElementRealigner')
local Rules=require('src.core.Rules')
local function create()
    local cfg=C:get_overlay_config()
    local active=C:get_active_point()
    local function visible()return ((not active.refresh_timer:is_paused() and cfg.display[0]) or (cfg.display_next_information[0] and C:get_next_point()~=nil)) end
    local overlay=Overlay.new(cfg,function()return Realign:is_preview('capture') or visible() end,function(self)
        if Realign:is_preview('capture') and not visible()then
            self:TextRGB(string.format('{FFFFFF}%s Point Capper: {5CCCE6}Preview Family (MP2) {FFFFFF}| Estimated Time Left: {5CCCE6}1 minute',fa('SHIELD')))
            return
        end
        if not active.refresh_timer:is_paused() and cfg.display[0] then
            if active.refresh_timer:is_ready() then
                active.refresh_timer:trigger()
                samp_send_hidden_command('pointinfo')
            end
            local minutes=active.time_left
            local unit=minutes==1 and 'minute' or 'minutes'
            local name=Rules.point_code(active.name) or Rules.trim(Rules.strip(active.name or ''))
            local location=name~='' and (' ('..name..')') or ''
            self:TextRGB(string.format('{FFFFFF}%s Point Capper: {5CCCE6}%s%s {FFFFFF}| Estimated Time Left: {5CCCE6}%d %s',fa('SHIELD'),Rules.strip(active.captured_by),location,minutes,unit))
        elseif cfg.display_next_information[0] then
            local name=C:get_next_point()
            local data=name and C:get_point_data(name)
            if data then self:TextRGB(string.format('{FFFFFF}%s %s | {5CCCE6}%s {FFFFFF}| %s {5CCCE6}%s',fa('LOCATION_DOT'),name,Rules.strip(data.owner),fa('CLOCK'),Rules.capture_time(data.hours))) end
        end
    end)
    overlay.prepare_layout=Layout.position_point
    overlay.allowed_colors={['5CCCE6']=true}
    Layout.bind('point',overlay)
end
return {create=create}

end

package.preload['src.overlays.Turfs'] = function()
-- Appearance change only: Sputnik's minute values and render-time refresh are retained.
local C=require('src.components.Turfs')
local Overlay=require('src.ui.Overlay')
local fa=require('fAwesome7')
local Layout=require('src.ui.CaptureLayout')
local Realign=require('src.utils.ElementRealigner')
local Rules=require('src.core.Rules')
local function create()
    local cfg=C:get_overlay_config()
    local active=C:get_active_turf()
    local function visible()return (not active.refresh_timer:is_paused() and cfg.display_war_information[0]) or (cfg.display_next_information[0] and C:get_next_turf()~=nil) end
    local overlay=Overlay.new(cfg,function()return Realign:is_preview('capture') or visible() end,function(self)
        if Realign:is_preview('capture') and not visible()then
            self:TextRGB(string.format('{FFFFFF}%s Turf Capper: {5CCCE6}Preview Family (Pershing Sq.) {FFFFFF}| Time Left: {5CCCE6}7 minutes',fa('SHIELD')))
            return
        end
        if not active.refresh_timer:is_paused() and cfg.display_war_information[0] then
            if active.refresh_timer:is_ready() then
                active.refresh_timer:trigger()
                samp_send_hidden_command('turfinfo')
            end
            local minutes=active.time_left
            local unit=minutes==1 and 'minute' or 'minutes'
            local name=Rules.short_turf(active.name)
            local location=name~='' and (' ('..name..')') or ''
            self:TextRGB(string.format('{FFFFFF}%s Turf Capper: {5CCCE6}%s%s {FFFFFF}| Time Left: {5CCCE6}%d %s',fa('SHIELD'),Rules.strip(active.captured_by),location,minutes,unit))
        elseif cfg.display_next_information[0] then
            local name=C:get_next_turf()
            local data=name and C:get_turf_data(name)
            if data then self:TextRGB(string.format('{FFFFFF}%s %s | {5CCCE6}%s {FFFFFF}| %s {5CCCE6}%s',fa('LOCATION_DOT'),name,Rules.strip(data.owner),fa('CLOCK'),Rules.capture_time(data.hours))) end
        end
    end)
    overlay.allowed_colors={['5CCCE6']=true}
    Layout.bind('turf',overlay)
end
return {create=create}

end

package.preload['src.shared'] = function()
-- Module: F:\2025\EDrive\dev\luapack\src\shared.lua
local EventHandler = require("src.core.EventHandler")
local HotkeyManager = require("src.core.HotkeyManager")
local NotificationManager = require("src.ui.NotificationManager")

local shared_objects = {

    event_handler = EventHandler.new(),
    hotkey_manager = HotkeyManager.new(),
    notification = NotificationManager.new(),
}

return shared_objects

end

package.preload['src.ui.AllianceEditor'] = function()
local imgui=require('upmimgui')
local fa=require('fAwesome7')
local H=require('src.ui.Helpers')
local R=require('src.core.Rules')
local Import=require('src.core.GangImport')
local Picker=require('src.ui.SkinPicker')
local E={}
local function clear_fields(editor)
    editor.name='';editor.hex='';editor.skins='';editor.index=nil;editor.error=nil
end
function E:show(groups,on_save)
    self.groups={}
    for i,g in ipairs(groups)do self.groups[i]=g end
    self.on_save=on_save;self.open=true
    Import.visible=false
    clear_fields(self)
end
local function apply_fields(editor)
    local name=R.trim(editor.name)
    local ids=R.skins(editor.skins)
    if name=='' or not editor.hex:match('^%x%x%x%x%x%x$') or not ids then
        editor.error='Enter a name, six HEX digits and valid skin IDs.'
        return false
    end
    editor.groups[editor.index or (#editor.groups+1)]={name=name,hex=editor.hex:upper(),skins=ids}
    return true
end
local function color(hex)
    local n=tonumber(hex,16) or 0
    return imgui.ImVec4(math.floor(n/65536)/255,math.floor(n/256)%256/255,n%256/255,1)
end
function E:render()
    if self.open then imgui.OpenPopup('Manual gangs');self.open=false end
    local display=imgui.GetIO().DisplaySize
    local width=math.min(460,display.x-32)
    local height=math.min(740,display.y-48)
    imgui.SetNextWindowSize(imgui.ImVec2(width,height),imgui.Cond.Always)
    if not imgui.BeginPopupModal('Manual gangs',nil,imgui.WindowFlags.NoResize+imgui.WindowFlags.NoScrollbar+imgui.WindowFlags.NoScrollWithMouse)then return end
    local avail=imgui.GetContentRegionAvail()
    imgui.BeginChild('gang_editor_body',imgui.ImVec2(0,math.max(80,avail.y-58)),false)
    local save_edit=false
    if self.index then
        imgui.TextColored(imgui.ImVec4(.58,.8,1,1),'Editing  /  %s',self.groups[self.index].name)
        imgui.Separator()
    end
    if imgui.AnimButton(fa('SHIRT')..' Skins') then
        Picker:show(R.skins(self.skins) or {},function(ids)self.skins=table.concat(ids,', ')end)
    end
    if imgui.IsItemHovered()then imgui.SetTooltip('Choose skins by clicking their images.')end
    imgui.SameLine()
    if imgui.AnimButton('Auto import')then Import:toggle()end
    if imgui.IsItemHovered()then imgui.SetTooltip('Choose a gang from /gangs to fill in its name and color.')end
    if Import.visible then
        imgui.SameLine()
        if imgui.AnimButton('Refresh') then Import:refresh() end
        if imgui.IsItemHovered() then imgui.SetTooltip('Check /gangs again. Allow six seconds between requests.') end
        if Import.error then imgui.TextWrapped(Import.error) end
        if Import.importing then imgui.TextDisabled('Importing gangs...')end
        for i,g in ipairs(Import.rows)do
            imgui.PushStyleColor(imgui.Col.Text,color(g.hex))
            if imgui.Selectable(g.name..'##import'..i,false,imgui.SelectableFlags.NoAutoClosePopups)then
                self.name=g.name;self.hex=g.hex;self.error=nil;Import.visible=false
            end
            imgui.PopStyleColor()
        end
        if not Import.importing and #Import.rows==0 then imgui.TextDisabled('No gang list yet. Try Auto import again.')end
        imgui.Separator()
    end
    local field_width=imgui.GetContentRegionAvail().x
    imgui.Text('Name');self.name=H.input('##gang_name',self.name,'Gang name',field_width,40)
    imgui.Text('Hex color code');self.hex=H.input('##gang_hex',self.hex,'1E3348',field_width-44,6)
    imgui.SameLine();imgui.ColorButton('##color_preview',color(self.hex))
    imgui.Text('Skins (ID)');self.skins=H.input('##gang_skins',self.skins,'1, 2, 3, 10, 11, 22, 35',field_width,2048)
    if imgui.IsItemHovered()then imgui.SetTooltip('Format: 1, 2, 3, 10, 11, 22, 35')end
    if self.index then
        if imgui.AnimButton('Cancel edit') then clear_fields(self) end
        imgui.SameLine()
        save_edit=imgui.AnimButton('Save changes')
        if imgui.IsItemHovered() then imgui.SetTooltip('Save this edit and all staged groups, then close.') end
    elseif imgui.AnimButton('Add') and apply_fields(self) then
        clear_fields(self)
    end
    if self.error then imgui.TextWrapped(self.error)end
    if #self.groups>0 then
        imgui.Separator();imgui.Text('Groups')
        for i,g in ipairs(self.groups)do
            imgui.PushID(i)
            if imgui.AnimButton(fa('TRASH')..'##remove')then
                table.remove(self.groups,i)
                clear_fields(self)
            else
                imgui.SameLine()
                if imgui.Selectable(g.name,self.index==i,imgui.SelectableFlags.NoAutoClosePopups)then
                    self.name=g.name;self.hex=g.hex;self.skins=table.concat(g.skins,', ');self.index=i;self.error=nil
                end
            end
            imgui.PopID()
        end
    end
    imgui.EndChild()
    imgui.Separator()
    local button_width=math.min(150,(imgui.GetContentRegionAvail().x-12)/2)
    if (imgui.AnimButton('Save',imgui.ImVec2(button_width,38)) or save_edit) and (not self.index or apply_fields(self)) then
        if self.on_save(self.groups) then imgui.CloseCurrentPopup()
        else self.error='Could not save groups. Please try again.' end
    end
    imgui.SameLine();if imgui.AnimButton('Cancel',imgui.ImVec2(button_width,38))then imgui.CloseCurrentPopup()end
    Picker:render()
    imgui.EndPopup()
end
return E

end

package.preload['src.ui.CaptureLayout'] = function()
-- Shared screen-space anchor; spacing remains four pixels at any resolution.
local L={}
function L.bind(kind,overlay) L[kind]=overlay end
local function horizontal(cfg)return cfg.horizontal and cfg.horizontal[0]end
local function scale(cfg)return cfg.scale and cfg.scale[0] or 1 end
local function sync(cfg,anchor)
    if cfg.scale and anchor.scale then cfg.scale[0]=anchor.scale[0] end
    if cfg.horizontal and anchor.horizontal then cfg.horizontal[0]=anchor.horizontal[0] end
end
local function extent(overlay,axis)
    if not overlay or not overlay.condition() then return 0 end
    local cfg=overlay.config
    local value
    if axis=='x' then value=overlay.last_width else value=overlay.last_height end
    if value then return value*scale(cfg)/(overlay.last_scale or scale(cfg))+4 end
    return ((axis=='x' and cfg.font_size[0]*18 or cfg.font_size[0]+2)+cfg.padding[0]*2)*scale(cfg)+4
end
function L.position_point()
    if not L.turf or not L.point then return end
    local imgui=require('upmimgui')
    local height=imgui.GetIO().DisplaySize.y
    if height<=0 then return end
    local anchor=L.turf.config
    local cfg=L.point.config
    sync(cfg,anchor)
    if horizontal(anchor) then
        cfg.pos.x[0]=anchor.pos.x[0];cfg.pos.y[0]=anchor.pos.y[0]
        return anchor.pos,0,extent(L.turf,'x')*(anchor.pos.x[0]>0.5 and -1 or 1)
    end
    local offset=0
    if L.turf.condition() then
        offset=extent(L.turf,'y')
    end
    cfg.pos.x[0]=anchor.pos.x[0]
    cfg.pos.y[0]=anchor.pos.y[0]+offset/height
end
local function row_spacing(overlay)
    return extent(overlay,'y')
end

function L.position_vest()
    if not L.vest_to then return end
    local anchor=L.vest_to.config
    if L.vest_by then sync(L.vest_by.config,anchor) end
    if horizontal(anchor) then return anchor.pos,0,extent(L.vest_to,'x')*(anchor.pos.x[0]>0.5 and -1 or 1) end
    return anchor.pos,row_spacing(L.vest_to)
end

function L.position_vest_cooldown()
    local cooldown=L.vest_cooldown
    local cfg=cooldown.config
    local anchor=cfg.pos
    if horizontal(cfg) then
        return anchor,0,(extent(L.vest_to,'x')+extent(L.vest_by,'x'))*(anchor.x[0]>0.5 and -1 or 1)
    end
    local height=require('upmimgui').GetIO().DisplaySize.y
    local gap=row_spacing(cooldown)
    local padding_delta=(cfg.padding[0]-(cfg.padding_anchor or cfg.padding[0]))*scale(cfg)
    if anchor.y[0]*height-padding_delta>=gap then return anchor,-gap end

    -- At the top edge, use the space beside the first offer.
    local offer=L.vest_to.condition() and L.vest_to or L.vest_by
    if not offer or not offer.condition() then return anchor,0 end
    local direction=anchor.x[0]>0.5 and -1 or 1
    return anchor,0,extent(offer,'x')*direction
end
return L

end

package.preload['src.ui.Dialogs'] = function()
-- Client-only SA-MP dialogs. Never submits a locally-owned dialog to HZG.
local D={queue={},active=nil,id=32760}
function D.show(title,text,style,button,callback,required,eligible,tag,allow_escape)
    D.queue[#D.queue+1]={title=title,text=text,style=style,button=button,callback=callback,required=required,eligible=eligible,tag=tag,allow_escape=allow_escape}
end
function D.cancel(tag)
    for i=#D.queue,1,-1 do if D.queue[i].tag==tag then table.remove(D.queue,i) end end
    if D.active and D.active.tag==tag then
        D.active=nil
        if sampIsDialogActive() and sampGetCurrentDialogId()==D.id then sampCloseCurrentDialogWithButton(0) end
    end
end
function D.start(recovery)
    if recovery then
        -- RPC 62 is DialogResponse. This path works before loading SAMP.Lua.
        addEventHandler('onSendRpc',function(id,stream)
            if id~=62 then return end
            local offset=raknetBitStreamGetReadOffset(stream)
            raknetBitStreamSetReadOffset(stream,0)
            local dialog_id=raknetBitStreamReadInt16(stream)
            raknetBitStreamSetReadOffset(stream,offset)
            if dialog_id==D.id then return false end
        end)
    else
        require('src.shared').event_handler:register('SEND_DIALOG_RESPONSE',function(id) return id==D.id end,function() return false end)
    end
    lua_thread.create(function()
        while true do
            if not D.active and #D.queue>0 and not sampIsDialogActive() then
                D.active=table.remove(D.queue,1)
                if D.active.eligible and not D.active.eligible() then D.active=nil
                else sampShowDialog(D.id,D.active.title,D.active.text,D.active.button,D.active.required and '' or 'Cancel',D.active.style) end
            elseif D.active then
                local result,button,list,input=sampHasDialogRespond(D.id)
                if result then
                    local item=D.active;D.active=nil
                    if button~=1 and item.required and not item.allow_escape then table.insert(D.queue,1,item)
                    elseif button==1 and item.callback then item.callback(list,input) end
                elseif sampIsDialogActive() and sampGetCurrentDialogId()~=D.id then
                    table.insert(D.queue,1,D.active);D.active=nil
                end
            end
            wait(20)
        end
    end)
end
return D

end

package.preload['src.ui.EventVestEditor'] = function()
local ui=require('upmimgui')
local H=require('src.ui.Helpers')
local Rules=require('src.core.Rules')
local Picker=require('src.ui.SkinPicker')
local E={}
local title='Event vesting'
local function copy(items)
    local result={}
    for i,value in ipairs(items) do result[i]=value end
    return result
end
local function key(name) return (name:lower():gsub(' +','_')) end
local function contains(names,name)
    local wanted=key(name)
    for _,other in ipairs(names) do if key(other)==wanted then return true end end
    return false
end
function E.matches(targets,skin,name)
    for _,id in ipairs(targets.skins) do if id==skin then return true end end
    return name~=nil and contains(targets.names,name)
end
function E:show(targets,save)
    self.names=copy(targets.names)
    self.skins=copy(targets.skins)
    self.save=save
    self.open=true
    self.query='';self.error=nil;self.results={};self.search=nil
end
local function suggestions(self,query)
    if query=='' then return {} end
    local now=os.clock()
    if query==self.search and now<self.next_search then return self.results end
    self.search=query;self.next_search=now+0.5
    local names={}
    local ok,own=sampGetPlayerIdByCharHandle(PLAYER_PED)
    for id=0,sampGetMaxPlayerId(false) do
        if not (ok and own==id) and sampIsPlayerConnected(id) then
            local name=sampGetPlayerNickname(id)
            if name and key(name):find(query,1,true) and not contains(self.names,name) then
                names[#names+1]=name
            end
        end
    end
    table.sort(names,function(a,b)
        local x,y=key(a),key(b)
        local i,j=x:find(query,1,true),y:find(query,1,true)
        if i==j then return x<y end
        return i<j
    end)
    self.results=names
    return names
end
local function add(self,name)
    if #name<3 or #name>24 or not name:match('^[%w_%.%[%]%(%)%$@=]+$') then
        self.error='Enter a full player name or choose a suggestion.'
    elseif contains(self.names,name) then self.error='Player already added.'
    else
        self.names[#self.names+1]=name
        self.query='';self.error=nil;self.search=nil
    end
end
local function heading(label,count)
    ui.TextColored(ui.ImVec4(.58,.8,1,1),'%s',label..'   /   '..count)
end
local function players(self)
    heading('Players',#self.names)
    local width=ui.GetContentRegionAvail().x
    self.query=H.input('##event_name',self.query,'Search the tab list',width-68,24)
    ui.SameLine()
    if ui.AnimButton('Add##event',ui.ImVec2(60,0)) then add(self,(Rules.trim(self.query):gsub(' +','_'))) end
    local query=key(Rules.trim(self.query))
    if query~='' then
        local matches=suggestions(self,query)
        ui.BeginChild('suggestions',ui.ImVec2(0,math.min(120,ui.GetContentRegionAvail().y*.5)),true)
        if #matches==0 then ui.TextWrapped('No online matches. Use Add for a full offline name.') end
        for _,name in ipairs(matches) do
            if ui.Selectable(name..'##online',false,ui.SelectableFlags.NoAutoClosePopups) then add(self,name) end
        end
        ui.EndChild()
    end
    ui.Separator()
    if #self.names==0 then ui.TextDisabled('No players selected') end
    for i,name in ipairs(self.names) do
        ui.PushID(i)
        local remove=ui.AnimButton('-##player')
        ui.SameLine();ui.TextUnformatted(name)
        ui.PopID()
        if remove then table.remove(self.names,i);self.search=nil;break end
    end
end
local function skins(self)
    heading('Skins',#self.skins)
    if ui.AnimButton('Choose skins',ui.ImVec2(ui.GetContentRegionAvail().x,0)) then
        Picker:show(self.skins,function(ids) self.skins=ids end)
    end
    ui.Separator()
    if #self.skins==0 then ui.TextDisabled('No skins selected')
    else ui.TextDisabled('Click a skin to remove it.') end
    local cols=math.max(1,math.floor(ui.GetContentRegionAvail().x/94))
    if #self.skins>0 and ui.BeginTable('event_grid',cols) then
        local remove
        for i,id in ipairs(self.skins) do
            ui.TableNextColumn();ui.PushID(id)
            local pos=ui.GetCursorScreenPos()
            local size=ui.ImVec2(80,130)
            local tex=ui.IsRectVisible(size) and Picker:texture(id)
            if ui.InvisibleButton('##event_skin',size) then remove=i end
            local hover=ui.IsItemHovered()
            local draw=ui.GetWindowDrawList()
            local bottom=ui.ImVec2(pos.x+80,pos.y+130)
            local bg=hover and ui.ImVec4(.45,.16,.18,1) or ui.ImVec4(.11,.16,.22,1)
            draw:AddRectFilled(pos,bottom,ui.GetColorU32(bg),6)
            if tex then draw:AddImage(tex,ui.ImVec2(pos.x+10,pos.y),ui.ImVec2(pos.x+70,pos.y+106)) end
            local label='ID '..id
            draw:AddText(ui.ImVec2(pos.x+40-ui.CalcTextSize(label).x/2,pos.y+106),0xFFFFFFFF,label)
            if hover then ui.SetTooltip('Remove skin '..id) end
            ui.PopID()
        end
        ui.EndTable()
        if remove then table.remove(self.skins,remove) end
    end
end
function E:render()
    if self.open then ui.OpenPopup(title);self.open=false end
    if not ui.IsPopupOpen(title) then return end
    local screen=ui.GetIO().DisplaySize
    ui.SetNextWindowSize(ui.ImVec2(math.min(820,screen.x-32),math.min(570,screen.y-40)),ui.Cond.Always)
    if not ui.BeginPopupModal(title,nil,ui.WindowFlags.NoResize) then return end
    ui.TextWrapped('Auto Vest matches any listed player or anyone wearing a selected skin.')
    ui.Separator()
    local space=ui.GetContentRegionAvail()
    local height=math.max(135,space.y-92)
    ui.BeginChild('event_players',ui.ImVec2(math.floor(space.x*.46),height),true)
    players(self);ui.EndChild()
    ui.SameLine()
    ui.BeginChild('event_skins',ui.ImVec2(0,height),true)
    skins(self);ui.EndChild()
    ui.Separator()
    if ui.AnimButton('Save event',ui.ImVec2(145,36)) then
        if self.save({names=self.names,skins=self.skins}) then ui.CloseCurrentPopup()
        else self.error='Could not save event. Try again.' end
    end
    ui.SameLine()
    if ui.AnimButton('Cancel##event',ui.ImVec2(110,36)) then ui.CloseCurrentPopup() end
    if self.error then ui.TextWrapped(self.error)
    elseif #self.names+#self.skins==0 then ui.TextDisabled('An empty list will vest nobody.') end
    Picker:render()
    ui.EndPopup()
end
return E

end

package.preload['src.ui.Helpers'] = function()
local imgui=require('upmimgui')
local shared=require('src.shared')
local H={color=imgui.ImVec4(30/255,51/255,72/255,1)}
H.position_label='Change overlay position - Left mouse click to save | ESC to cancel | Scroll wheel up and down to change size'
function H.position_tip()
    if imgui.IsItemHovered() then
        imgui.SetTooltip('%s','Mouse button 1: save position and size\nESC: cancel changes\nScroll wheel up/down: change size in 2% steps')
    end
end
function H.position_text(width,button_width)
    imgui.BeginGroup()
    imgui.PushTextWrapPos(math.max(40,width-button_width-12))
    imgui.TextWrapped(H.position_label)
    imgui.PopTextWrapPos()
    imgui.EndGroup()
    imgui.SameLine(width-button_width)
end
H.reset_size_width=100
function H.reset_size_button(configs,prefix)
    if imgui.AnimButton('Reset size##'..prefix,imgui.ImVec2(H.reset_size_width,0)) then
        for _,cfg in ipairs(configs) do cfg.scale[0]=1 end
        save_config()
    end
end
function H.realign(configs,prefix)
    local saved={}
    for i,cfg in ipairs(configs) do
        cfg.scale=cfg.scale or imgui.new.float(1)
        saved[i]={x=cfg.pos.x[0],y=cfg.pos.y[0],scale=cfg.scale[0]}
    end
    require('src.utils.ElementRealigner'):realign_element(function(x,y)
        for _,cfg in ipairs(configs) do cfg.pos.x[0]=x;cfg.pos.y[0]=y end
    end,{
        preview=prefix,
        on_resize=function(steps)
            local scale=math.floor(math.max(0.5,math.min(2,configs[1].scale[0]+steps*0.02))*100+0.5)/100
            for _,cfg in ipairs(configs)do cfg.scale[0]=scale end
        end,
        on_cancel=function()
            for i,cfg in ipairs(configs)do
                cfg.pos.x[0]=saved[i].x;cfg.pos.y[0]=saved[i].y;cfg.scale[0]=saved[i].scale
            end
        end,
    })
end
function H.toggle(label,id,value,width,tip)
    imgui.Text(label)
    if tip and imgui.IsItemHovered() then imgui.SetTooltip(tip) end
    imgui.SameLine(width-imgui.ToggleButtonWidth())
    return imgui.ToggleButton('##'..id,value)
end
function H.bind(label,id,cfg,width)
    imgui.Text(label);imgui.SameLine(width-180)
    local keys=shared.hotkey_manager:draw_key_editor(id,imgui.ImVec2(180,0))
    if keys then cfg.keys=keys end
end
function H.position(configs,prefix)
    imgui.DrawChild('Position##'..prefix,function(width)
        H.position_text(width,200+H.reset_size_width+2*imgui.GetStyle().ItemSpacing.x)
        if imgui.AnimButton('Style##'..prefix,imgui.ImVec2(80,0)) then
            local horizontal=not configs[1].horizontal[0]
            for _,cfg in ipairs(configs)do cfg.horizontal[0]=horizontal end
            save_config()
        end
        if imgui.IsItemHovered()then imgui.SetTooltip('Changes the style of the overlay. Stacked and Vertical')end
        imgui.SameLine()
        H.reset_size_button(configs,prefix)
        imgui.SameLine()
        if imgui.AnimButton('Position##'..prefix,imgui.ImVec2(120,0)) then
            H.realign(configs,prefix)
        end
        H.position_tip()
    end)
end
H.open=require('src.utils.Browser')
function H.input(label,value,hint,width,len)
    return imgui.StyledInputText(label,value,hint,imgui.ImVec2(width or 250,0),len or 256)
end
return H

end

package.preload['src.ui.MainWindow'] = function()
-- Module: F:\2025\EDrive\dev\luapack\src\ui\MainWindow.lua

local fa = require("fAwesome7")
local imgui = require("upmimgui")
local vk = require("vkeys")
local Search = require("src.ui.SettingsSearch")

local WINDOW = {
    SIZE = imgui.ImVec2(85, 40),
    SIDEBAR_WIDTH = 12,
    FLAGS = imgui.WindowFlags.NoCollapse + imgui.WindowFlags.NoTitleBar + imgui.WindowFlags.NoResize,
}

-- Crop the nearly transparent top and bottom rows of leone-logo.png in place.
-- A matching change to the drawn height keeps the icon and title at their original scale.
local LOGO_TOP = 96 / 1312
local LOGO_BOTTOM = 1176 / 1312
local LOGO_HEIGHT_RATIO = LOGO_BOTTOM - LOGO_TOP

local _main_window = {
    is_open = imgui.new.bool(false),
    pages = {},
    ordered_ids = {},
    shortcuts = {},
    current_page = nil,
    query = "",
    search_id = 0,
}

local function _rebuild_order()
    _main_window.ordered_ids = {}
    local pages = {}

    for id, data in pairs(_main_window.pages) do
        table.insert(pages, { id = id, title = data.title or "", order = data.order or (id == "phone" and 999 or 10) })
    end

    table.sort(pages, function(a, b) if a.order ~= b.order then return a.order < b.order end
        return a.title < b.title end)

    for _, p in ipairs(pages) do
        table.insert(_main_window.ordered_ids, p.id)
    end

    if not _main_window.current_page and #_main_window.ordered_ids > 0 then
        _main_window.current_page = _main_window.ordered_ids[1]
    end
end

local function _clear_search()
    if _main_window.query=='' then return end
    _main_window.query=''
    -- ImGui retains an active edit buffer by widget ID. Discard it on an external clear.
    _main_window.search_id=_main_window.search_id+1
end

local function _select_page(id,anchor)
    local page=_main_window.pages[id]
    if not page then return end
    _clear_search()
    _main_window.current_page=id
    _main_window.jump=anchor
    _main_window.jump_layout=anchor~=nil
    if anchor and page.prepare_search then page.prepare_search() end
end

local function _render_sidebar(sidebar_width, content_width)
    local style = imgui.GetStyle()
    local window_padding = style.WindowPadding

    imgui.BeginChild(
        "sidebar_area",
        imgui.ImVec2(sidebar_width, 0),
        false,
        imgui.WindowFlags.NoScrollbar
    )

    imgui.SetCursorPosY(window_padding.y / 2)
    if not _main_window.logo_tried then
        _main_window.logo_tried=true
        local ok,texture=pcall(imgui.CreateTextureFromFile,getWorkingDirectory()..'/resource/Leone Menu/leone-logo.png')
        if ok then _main_window.logo=texture end
    end
    if _main_window.logo then
        imgui.SetCursorPosX(window_padding.x)
        imgui.Image(_main_window.logo, imgui.ImVec2(content_width, content_width * LOGO_HEIGHT_RATIO),
            imgui.ImVec2(0, LOGO_TOP), imgui.ImVec2(1, LOGO_BOTTOM))
    else
        imgui.TextColored(imgui.ImVec4(30/255,51/255,72/255,1),'Leone Menu')
    end
    imgui.SetCursorPosX(window_padding.x)
    local clear_width=_main_window.query~='' and imgui.GetFrameHeight()+imgui.GetStyle().ItemSpacing.x or 0
    _main_window.query=imgui.StyledInputText('##settings_search'.._main_window.search_id,_main_window.query,'Search settings',
        imgui.ImVec2(content_width-clear_width,0),128)
    if clear_width>0 then
        imgui.SameLine()
        if imgui.AnimButton('x##clear_search',imgui.ImVec2(imgui.GetFrameHeight(),imgui.GetFrameHeight())) then
            _clear_search()
        end
        if imgui.IsItemHovered() then imgui.SetTooltip('Clear search') end
    end
    -- Tighten the gaps only if the screen height caps the window.
    local page_count = #_main_window.ordered_ids
    local sidebar_bottom = imgui.GetWindowPos().y + imgui.GetWindowSize().y
    local first_row_y = imgui.GetCursorScreenPos().y + imgui.GetScrollY()
    local available_height = sidebar_bottom - first_row_y
    local row_spacing = math.floor((available_height - page_count * imgui.PageButtonHeight()) / math.max(1, page_count - 1))
    row_spacing = math.max(0, math.min(style.ItemSpacing.y, row_spacing))
    imgui.PushStyleVar(imgui.StyleVar.ItemSpacing, imgui.ImVec2(style.ItemSpacing.x, row_spacing))

    for _, id in ipairs(_main_window.ordered_ids) do
        local page = _main_window.pages[id]
        imgui.SetCursorPosX(window_padding.x)

        if imgui.PageButton(_main_window.current_page == id, page.icon, page.title, content_width, nil, page.icon_box_color) then
            _select_page(id)
        end
    end

    imgui.PopStyleVar()
    imgui.EndChild()
end

local function _render_results(query)
    local results=Search.find(query,_main_window.pages)
    imgui.Heading('Search results')
    if #results==0 then
        imgui.TextDisabled('No settings match your search.')
        return
    end
    for i,result in ipairs(results) do
        imgui.PushID(i)
        imgui.TextColored(imgui.ImVec4(0.58,0.68,0.77,1),result.heading)
        for _,label in ipairs(result.items) do
            local clipped=imgui.CalcTextSize(label).x>imgui.GetContentRegionAvail().x
            if imgui.Selectable(label,false) then _select_page(result.page,result.anchor) end
            if clipped and imgui.IsItemHovered() then imgui.SetTooltip(label) end
        end
        imgui.PopID()
        imgui.Separator()
    end
end

local function _render_content()
    local query=_main_window.query:match('^%s*(.-)%s*$')
    local searching=query~=''
    local key=searching and 'settings_search' or _main_window.current_page
    imgui.BeginChild("content_area##" .. tostring(key),imgui.ImVec2(0,0),false,imgui.WindowFlags.NoBackground)
    local page = _main_window.pages[_main_window.current_page]

    if searching then
        if _main_window.previous_query~=query then imgui.SetScrollY(0) end
        _render_results(query)
    elseif page then
        if page.render_function then
            local target=_main_window.jump
            if target and not _main_window.jump_layout then
                imgui.BeforeSettingsSection=function(name)
                    if name==target then
                        imgui.SetScrollFromPosY(imgui.GetCursorPosY()-imgui.GetScrollY(),0)
                        _main_window.jump=nil
                    end
                end
            end
            page.render_function()
            imgui.BeforeSettingsSection=nil
            if _main_window.jump_layout then
                -- Auto-sized cards have their measured heights on the next frame.
                _main_window.jump_layout=false
            elseif _main_window.jump then
                imgui.SetScrollY(0)
                _main_window.jump=nil
            end
        else
            imgui.Text("No render function for: " .. page.title)
        end
    else
        imgui.Text("No content")
    end

    -- A stale active control must not leave the page unable to consume wheel input.
    local wheel=imgui.GetIO().MouseWheel
    local y=imgui.GetScrollY()
    _main_window.previous_query=searching and query or nil
    local any_popup=imgui.IsPopupOpen('',imgui.PopupFlags.AnyPopupId+imgui.PopupFlags.AnyPopupLevel)
    if wheel~=0 and not any_popup and imgui.IsWindowHovered(imgui.HoveredFlags.ChildWindows) then
        local previous=_main_window.scroll_sample
        if previous and previous.page==key and math.abs(previous.y-y)<0.1 then
            imgui.SetScrollY(math.max(0,math.min(imgui.GetScrollMaxY(),y-wheel*imgui.GetFontSize()*5)))
        end
    end
    _main_window.scroll_sample={page=key,y=y}
    imgui.EndChild()
end

local function _render_window()
    local hotkeys=require("src.shared").hotkey_manager
    hotkeys.hovered_editor=nil
    hotkeys:flush_ui_input()
    local display = imgui.GetIO().DisplaySize
    local style = imgui.GetStyle()
    local sidebar_width = imgui.ScaleValue(WINDOW.SIDEBAR_WIDTH)
    local content_width = sidebar_width - style.WindowPadding.x * 2
    local page_count = #_main_window.ordered_ids
    local sidebar_height = style.WindowPadding.y / 2 + content_width * LOGO_HEIGHT_RATIO + imgui.GetFrameHeight()
        + page_count * math.ceil(imgui.PageButtonHeight()) + (page_count + 1) * style.ItemSpacing.y
    local needed_height = math.ceil(sidebar_height + style.WindowPadding.y * 2)
    local window_height = math.min(display.y - 32, math.max(imgui.ScaleValue(WINDOW.SIZE.y), needed_height))

    imgui.SetNextWindowPos(imgui.ImVec2(display.x / 2, display.y / 2), imgui.Cond.FirstUseEver, imgui.ImVec2(0.5, 0.5))
    imgui.SetNextWindowSize(imgui.ImVec2(math.min(display.x - 32, imgui.ScaleValue(WINDOW.SIZE.x)), window_height))

    if imgui.Begin("##main_window", _main_window.is_open, WINDOW.FLAGS) then
        _render_sidebar(sidebar_width, content_width)
        imgui.SameLine()
        _render_content()
    end
    imgui.End()
end

local function _register()
    imgui.OnFrame(function() return _main_window.is_open[0] end, _render_window)

    addEventHandler("onWindowMessage", function(msg, wparam)
        if msg == 0x0100 and wparam == vk.VK_ESCAPE and _main_window.is_open[0] then
            if require("src.shared").hotkey_manager:claims_escape() then return end
            if _main_window.query~='' then
                _main_window.query=''
            else
                _main_window.is_open[0] = false
                save_config()
            end
            consumeWindowMessage(true, false)
        end
    end)

    addEventHandler('onScriptTerminate', function(scr)
        if scr == thisScript() then
            _main_window.is_open[0] = false
            save_config()
        end
    end)

end

local MainWindow = {}

function MainWindow:add_page(id, cfg)
    if not id or not cfg or not cfg.render_function then return false end

    cfg.title = cfg.title or "No title"
    cfg.icon = cfg.icon or fa("CIRCLE")
    cfg.icon_box_color = imgui.ImVec4(30/255,51/255,72/255,1)

    _main_window.pages[id] = cfg
    _rebuild_order()

    if cfg.shortcut then
        _main_window.shortcuts[cfg.shortcut] = id
        sampRegisterChatCommand(cfg.shortcut, function()
            _main_window.current_page = id
            _main_window.is_open[0] = true
        end)
    end

    return true
end

function MainWindow:select_page(id)
    _select_page(id)
end

function MainWindow:is_open()
    return _main_window.is_open[0]
end

function MainWindow:show(shortcut)
    if shortcut then
        local target = _main_window.shortcuts[shortcut]
        if _main_window.pages[target] then
            _select_page(target)
        end
    end
    _main_window.is_open[0] = true
end

function MainWindow:hide(persist)
    _main_window.is_open[0] = false
    require('src.shared').hotkey_manager.hovered_editor=nil
    if persist~=false then save_config() end
end

_register()

return MainWindow

end

package.preload['src.ui.NotificationManager'] = function()
-- Small internal status feedback; Sputnik's removed Notifications feature is not registered.
local N={};N.__index=N
function N.new() return setmetatable({types={INFO={},OK={},ERROR={}}},N) end
function N:show(text,kind) if msg then msg(text) else print('[Leone Menu] '..text) end end
return N

end

package.preload['src.ui.Overlay'] = function()
-- Module: F:\2025\EDrive\dev\luapack\src\ui\Overlay.lua

local bit = require("bit")
local imgui = require("upmimgui")
local fa = require("fAwesome7")

local ElementRealigner = require("src.utils.ElementRealigner")

local OVERLAY_FLAGS = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.AlwaysAutoResize +
    imgui.WindowFlags.NoSavedSettings + imgui.WindowFlags.NoFocusOnAppearing + imgui.WindowFlags.NoNav +
    imgui.WindowFlags.NoMove + imgui.WindowFlags.NoInputs

local Overlay = {}
Overlay.__index = Overlay

function Overlay.new(config, condition, render_content)
    local self = setmetatable({}, Overlay)

    self.config = config
    self.condition = condition
    self.render_content = render_content

    imgui.OnFrame(
        function() return pass_render_checks() and self.condition() end,
        function()
            -- MoonLoader can process acceptance/server events after the updater's
            -- visibility check but before D3DPresent. Re-check current state here.
            if pass_render_checks() and self.condition() then self:render() end
        end
    ).HideCursor = true

    return self
end

function Overlay.setup_overlay_defaults(display, pos_x, pos_y, font_size, padding, border_thickness, rounding, bg_render,
                                        bg_color, border_render, border_color)
    return {
        display = imgui.new.bool(display ~= false),
        pos = {
            x = imgui.new.float(pos_x or 0.5),
            y = imgui.new.float(pos_y or 0.5)
        },
        font_size = imgui.new.int(font_size or 20),
        scale = imgui.new.float(1),
        horizontal = imgui.new.bool(false),
        padding = imgui.new.int(padding or 4),
        border_thickness = imgui.new.int(border_thickness or 1),
        rounding = imgui.new.int(rounding or 8),

        bg_render = imgui.new.bool(bg_render ~= false),
        bg_color = imgui.new.float[4](
            bg_color and bg_color[1] or 0,
            bg_color and bg_color[2] or 0,
            bg_color and bg_color[3] or 0,
            bg_color and bg_color[4] or 0.196
        ),

        border_render = imgui.new.bool(border_render ~= false),
        border_color = imgui.new.float[4](
            border_color and border_color[1] or 0,
            border_color and border_color[2] or 0,
            border_color and border_color[3] or 0,
            border_color and border_color[4] or 0.196
        ),
    }
end

function Overlay.render_overlay_settings(config, prefix, draw_extra_appearance)
    prefix = prefix or ""
    local cfg = config

    imgui.Dummy(imgui.ImVec2(0, 5))
    imgui.DrawChild("Position & Appearance##" .. prefix, function(width)
        imgui.Text("Overlay position on screen")
        imgui.SameLine(width - 100)
        if imgui.AnimButton(fa("RETWEET") .. " Position", imgui.ImVec2(100, 0)) then
            ElementRealigner:realign_element(
                function(x, y)
                    cfg.pos.x[0] = x
                    cfg.pos.y[0] = y
                end, {preview=prefix}
            )
        end

        imgui.Separator()
        imgui.Text("Draw a background")
        imgui.SameLine(width - imgui.ToggleButtonWidth())
        imgui.ToggleButton("bg_render", cfg.bg_render)
        imgui.SameLine(width - imgui.ToggleButtonWidth() - 34 - imgui.GetStyle().ItemSpacing.x)
        imgui.ColorEdit4("##bg_color", cfg.bg_color, imgui.ColorEditFlags.NoInputs)

        imgui.Separator()
        imgui.Text("Draw a border")
        imgui.SameLine(width - imgui.ToggleButtonWidth())
        imgui.ToggleButton("border_render", cfg.border_render)
        imgui.SameLine(width - imgui.ToggleButtonWidth() - 34 - imgui.GetStyle().ItemSpacing.x)
        imgui.ColorEdit4("##border_color", cfg.border_color, imgui.ColorEditFlags.NoInputs)
        if draw_extra_appearance then draw_extra_appearance(width) end
    end)

    imgui.Dummy(imgui.ImVec2(0, 5))
    imgui.DrawChild("Style Properties##" .. prefix, function(child_width)
        local sliders = {
            { id = "##font_size", value = cfg.font_size, min = 1, max = 64, text = "Font size" },
            { id = "##padding", value = cfg.padding, min = 0, max = 64, text = "Padding" },
            { id = "##border_thickness", value = cfg.border_thickness, min = 1, max = 64, text = "Border Thickness" },
            { id = "##rounding", value = cfg.rounding, min = 0, max = 64, text = "Rounding" },
        }

        local radius = imgui.ScaleValue(4)
        local spacing = imgui.ScaleValue(10)

        local total_width = #sliders * radius * 2 + (#sliders - 1) * spacing

        local start_x = math.max(0, (child_width - total_width) / 2)
        local start_y = imgui.GetCursorPos().y

        imgui.BeginGroup()
        for i, s in ipairs(sliders) do
            imgui.SetCursorPos(imgui.ImVec2(start_x + (i - 1) * (radius * 2 + spacing), start_y))
            imgui.SemiCircularSlider(s.id, s.value, s.min, s.max, radius, " px", nil, s.text)
        end
        imgui.EndGroup()
    end)
end

function Overlay:TextOutline(text, thickness)
    local pos = imgui.GetCursorPos()
    local scale=self.config.scale and self.config.scale[0] or 1
    for i = 1, thickness do
        local offset=i*scale
        imgui.SetCursorPos(imgui.ImVec2(pos.x + offset, pos.y))
        imgui.TextColored(imgui.ImVec4(0, 0, 0, 1), text)
        imgui.SetCursorPos(imgui.ImVec2(pos.x - offset, pos.y))
        imgui.TextColored(imgui.ImVec4(0, 0, 0, 1), text)
        imgui.SetCursorPos(imgui.ImVec2(pos.x, pos.y + offset))
        imgui.TextColored(imgui.ImVec4(0, 0, 0, 1), text)
        imgui.SetCursorPos(imgui.ImVec2(pos.x, pos.y - offset))
        imgui.TextColored(imgui.ImVec4(0, 0, 0, 1), text)
    end
    imgui.SetCursorPos(pos)
end

function Overlay:TextRGB(text)
    local cfg = self.config
    if not cfg then return end

    local style = imgui.GetStyle()
    local current_color = style.Colors[imgui.Col.Text]

    local function explode_rgba(rgba)
        local r = bit.band(bit.rshift(rgba, 24), 0xFF)
        local g = bit.band(bit.rshift(rgba, 16), 0xFF)
        local b = bit.band(bit.rshift(rgba, 8), 0xFF)
        local a = bit.band(rgba, 0xFF)
        return r, g, b, a
    end

    text = text:gsub('{(%x%x%x%x%x%x)}',function(c)
        c=c:upper()
        if self.allowed_colors and self.allowed_colors[c] then return '{'..c..'FF}' end
        if c=='FFFFFF' or c=='00FF00' or c=='6DFB6D' or c=='FF0000' or c=='FF4444' then return '{'..c..'FF}' end
        return '{1E3348FF}'
    end)

    local pos = 1
    local first_segment = true

    for tag_start, color_hex, tag_end in text:gmatch('()%{(%x%x%x%x%x%x%x%x)%}()') do

        local segment = text:sub(pos, tag_start - 1)
        if #segment > 0 then
            if not first_segment then
                imgui.SameLine(nil, 0)
            end

            imgui.PushFont(nil, cfg.font_size[0]*(cfg.scale and cfg.scale[0] or 1))
            self:TextOutline(segment, 2)
            imgui.TextColored(current_color, segment)
            imgui.PopFont()

            first_segment = false
        end

        local packed_color = tonumber(color_hex, 16)
        if packed_color then
            local r, g, b, a = explode_rgba(packed_color)
            current_color = imgui.ImVec4(r / 255, g / 255, b / 255, a / 255)
        end

        pos = tag_end
    end

    local remaining = text:sub(pos)
    if #remaining > 0 then
        if not first_segment then
            imgui.SameLine(nil, 0)
        end

        imgui.PushFont(nil, cfg.font_size[0]*(cfg.scale and cfg.scale[0] or 1))
        self:TextOutline(remaining, 1)
        imgui.TextColored(current_color, remaining)
        imgui.PopFont()
    end
end

function Overlay:render()
    local cfg = self.config
    if not cfg then return end
    local scale=cfg.scale and cfg.scale[0] or 1

    -- Layout may read ImGui state only here, on the selected render context.
    local anchor, offset_y, offset_x
    if self.prepare_layout then anchor,offset_y,offset_x=self.prepare_layout() end
    local display_size = imgui.GetIO().DisplaySize
    local pos = anchor or cfg.pos
    local pos_x = pos.x[0] * display_size.x
    local pos_y = pos.y[0] * display_size.y + (offset_y or 0)

    local pivot = imgui.ImVec2(0.0, 0.0)
    if pos_x > display_size.x * 0.5 then
        pivot.x = 1.0
    end

    cfg.padding_anchor=cfg.padding_anchor or cfg.padding[0]
    local delta=(cfg.padding[0]-cfg.padding_anchor)*scale
    pos_x=pos_x+(offset_x or 0)+(pivot.x==1 and delta or -delta)
    pos_y=pos_y-delta
    imgui.SetNextWindowPos(imgui.ImVec2(pos_x, pos_y), imgui.Cond.Always, pivot)

    if cfg.bg_render[0] then
        imgui.PushStyleColor(imgui.Col.WindowBg,
            imgui.ImVec4(cfg.bg_color[0], cfg.bg_color[1], cfg.bg_color[2], cfg.bg_color[3]))
    else

        imgui.PushStyleColor(imgui.Col.WindowBg, imgui.ImVec4(0, 0, 0, 0))
    end

    if cfg.border_render[0] and cfg.border_thickness[0] > 0 then
        imgui.PushStyleColor(imgui.Col.Border,
            imgui.ImVec4(cfg.border_color[0], cfg.border_color[1], cfg.border_color[2], cfg.border_color[3]))
        imgui.PushStyleVar(imgui.StyleVar.WindowBorderSize, cfg.border_thickness[0]*scale)
    else
        imgui.PushStyleColor(imgui.Col.Border, imgui.ImVec4(0, 0, 0, 0))
        imgui.PushStyleVar(imgui.StyleVar.WindowBorderSize, 0)
    end

    imgui.PushStyleVar(imgui.StyleVar.WindowPadding, imgui.ImVec2(cfg.padding[0]*scale, cfg.padding[0]*scale))
    imgui.PushStyleVar(imgui.StyleVar.WindowRounding, cfg.rounding[0]*scale)

    local window_name = "Overlay##" .. tostring(self)
    imgui.Begin(window_name, nil, OVERLAY_FLAGS)

    if self.render_content then
        self.render_content(self)
    end

    self.last_width = imgui.GetWindowWidth()
    self.last_height = imgui.GetWindowHeight()
    self.last_scale = scale
    imgui.End()

    imgui.PopStyleVar()
    imgui.PopStyleVar()
    imgui.PopStyleVar()
    imgui.PopStyleColor()
    imgui.PopStyleColor()
end

return Overlay

end

package.preload['src.ui.RendererRecovery'] = function()
local ffi = require('ffi')
local WM_SETFOCUS, WM_ACTIVATEAPP = 0x0007, 0x001C
local TEST_COOPERATIVE_LEVEL = 3 -- IDirect3DDevice9 vtable index.
local test_cooperative_level = ffi.typeof('long (__stdcall*)(void*)')

local function device_ready(renderer)
    local device = renderer.d3ddevice
    local methods = ffi.cast('void***', device)[0]
    return ffi.cast(test_cooperative_level, methods[TEST_COOPERATIVE_LEVEL])(device) == 0
end

return function(imgui)
    local renderer = package.loaded['leone.upmimgui.dx9']
    if not renderer then return end

    local lib = imgui.lib
    local invalidate = renderer.InvalidateDeviceObjects
    local new_frame = renderer.NewFrame
    local focus_generation = 0

    addEventHandler('onWindowMessage', function(message, wparam)
        if message == WM_SETFOCUS or (message == WM_ACTIVATEAPP and wparam ~= 0) then
            focus_generation = focus_generation + 1
        end
    end)

    function renderer:InvalidateDeviceObjects()
        if self.resources_invalidated or not self:SwitchContext() then return end
        invalidate(self)
        self.resources_invalidated = true

        -- ImGui 1.92 can discard the font atlas if invalidation leaves an
        -- already released texture marked WantDestroy instead of Destroyed.
        local textures = imgui.GetPlatformIO().Textures
        for i = 0, textures.Size - 1 do
            local texture = textures.Data[i]
            if texture.Status == lib.ImTextureStatus_WantDestroy and texture.TexID == 0
                and texture.BackendUserData == nil then
                texture:SetStatus(lib.ImTextureStatus_Destroyed)
            end
        end
    end

    function renderer:NewFrame()
        if self.destroyed then return end
        local regained_focus = self.focus_generation ~= nil and self.focus_generation ~= focus_generation
        self.focus_generation = focus_generation
        self.recover_resources = self.recover_resources or regained_focus
        self.skip_render = not device_ready(self)
        if self.skip_render then
            self.recover_resources = true
        elseif self.recover_resources then
            self:InvalidateDeviceObjects()
            self.recover_resources = false
        end
        return new_frame(self)
    end

    function renderer:EndFrame()
        if not self:SwitchContext() then return end
        imgui.Render()
        -- A lost D3D9 device can report successful uploads into dummy memory.
        if self.skip_render or not device_ready(self) then
            self.recover_resources = true
            return
        end
        lib.ImGui_ImplDX9_RenderDrawData(imgui.GetDrawData())
        self.resources_invalidated = false
    end

    jit.off(renderer.EndFrame)
end

end

package.preload['src.ui.SettingsSearch'] = function()
-- Search uses section names from the settings pages so results can jump to the rendered cards.
local S={}
local sections={
    {'home','Credits','Sputnik credits','Kev and Futurestunt','Garry forum and Discord'},
    {'home',false,'Reload Leone Menu','Check for updates','Alliance skins revision','Alliance skins included'},
    {'auto_vest','Auto Vest','Automatically vest nearby players - /avest','Aim and vest',
        'Command mode - /avmode or /ddmode to swap between Normal and DD','Alliance skins to be vested','Add gang and Auto import /gangs','Events - vest players by name or skin','HTML skin list URL',
        'Vest interval (seconds)','Offer if vest is below','Show offered-to overlay'},
    {'auto_vest','Accept Vest','Automatically accept vest offers priced at $200 - /av',
        'Automatically use faid - /afaid',
        'Accept if vest is below','Manual Accept','Manually accept vest',
        'Automatically stop accepting vest offers upon point completion','Show offered-by overlay'},
    {'auto_vest','Position##vesting','Vest overlay position and scroll wheel size','Overlay Style - Stacked and Vertical','Reset size of vest overlays'},
    {'backup','Backup','Show active backup requests','Gang backup keybind','All custom locations','Mention wanted level'},
    {'backup','Portable Radio','Show frequency in chat messages','Checks /fmotd for alliance frequency and changes freq'},
    {'backup','Position & Appearance##backup','Backup overlay position','Draw a background','Draw a border'},
    {'backup','Style Properties##backup','Font size','Padding','Border Thickness','Rounding'},
    {'blackmarket','Blackmarket','Select mode - /bms','Purchase keybind','Current Mode','Purchase gap (ms)','Mute fountains in Maximus Club',
        'Deagle + Health & Vest','Deagle + Sniper + Health & Vest',
        'Deagle + Spas12 + Health & Vest','Deagle + Sniper + Spas12 + Health & Vest'},
    {'find','Autofind','Find Player - /af','Cohort Player - /afco','Adjust Cooldown - /afcd','Suggested Cooldown'},
    {'find','Display##autofind','Hide Redmarker Message'},
    {'keybinds',false,'Custom command keybinds','Add a keybind'},
    {'miscellaneous','Font Selector','Change font for on-screen elements'},
    {'miscellaneous','Automatization','Automatically eject all players from vehicle when it catches fire',
        'Automatically accept $1 repair offers from players','Offer $1 repair to nearest driver or passenger',
        'Automatically accept lawyer offered at $200',
        'Automatically retry picking a vehicle lock after a failed attempt','Spam LMB while holding a Sprunk can to quickly recover health'},
    {'miscellaneous','Names & Colors','Resolve player IDs when written as "B20" to their actual name instead','Colorize admin/donator status in Global Chat (/g)'},
    {'miscellaneous','Frisking','Play sound when frisking a player who has a sniper rifle','Aim and frisk a player'},
    {'miscellaneous','Lawyering','Auto Lawyer - /al','Auto Lawyer nearest wanted','Auto Free - /afree','Auto Free nearest prisoner',
        'Cooldown on /afree and /al','Lawyer cooldown overlay position and scroll wheel size','Reset size of lawyer cooldown overlay'},
    {'miscellaneous','Random',"Skips over parachute but it reappears once you're falling - /skippara",'Anti Spam','Sign check - /si','Change insurance location - /ins',
        'Guard nearby players quickly (guardnear) - /v','Locate next or currently ongoing turf - /findturf','Quickly reconnect to the server - /recon',
        'Quickly reconnect to the server with a different name - /name <name>',
        'Quickly drop the weapon you have in your hand currently - /dw'},
    {'miscellaneous','Vehicles','Vehicle storage and typed slot preview - /vst /fv /vtow','Spawn/Despawn vehicle - /vst',
        'Find Vehicle - /fv','Tow vehicle - /vtow'},
    {'miscellaneous','Paycheck Weapons','Automatically drop bad weapons on paycheck','Configure which weapon gifts to drop - /dropgun'},
    {'ped_counter','Ped Counter','Show overlay with active ped slot count','Enable overlay outside interiors'},
    {'ped_counter','Position & Appearance##ped_counter','Ped counter overlay position','Draw a background','Draw a border','PEDS: text color','Number on the PEDS: text color','Sync text colors'},
    {'ped_counter','Style Properties##ped_counter','Font size','Padding','Border Thickness','Rounding'},
    {'capture','Turfs','Show upcoming turf war info','Show active turf war info',
        'Automatically capture turfs - /acapt','Run capture command periodically - /spamt','Capture spam interval'},
    {'capture','Points','Show upcoming point war info','Show active point war info','Automatically capture points - /acapp'},
    {'capture','Regroup checker','Checks the surrounding area for our own members','Quick usage - /rgcheck','RGCHECK'},
    {'capture','Position##capture','Turf and point overlay position and scroll wheel size','Overlay Style - Stacked and Vertical','Reset size of turf and point overlays'},
    {'phone','Phone','Show Player ID','Colorize Name','Hide Extra Lines'},
    {'phone','SMS & Call Players','Send SMS - /pm','Call a player - /pcall'},
    {'phone','Weapons','Aim and sell weapons - /sellgun','Craft weapons for yourself - /makegun','Auto accept weapons if offered at 1$ or 0$'}
}
function S.find(query,pages)
    local terms={}
    for term in query:lower():gmatch('%S+') do terms[#terms+1]=term end
    if #terms==0 then return {} end
    local results={}
    for _,section in ipairs(sections) do
        local id,anchor=section[1],section[2]
        local page=pages[id]
        if page then
            local group=anchor and anchor:gsub('##.*$','') or page.title
            local function matches(text)
                text=text:lower()
                for _,term in ipairs(terms) do
                    if not text:find(term,1,true) then return false end
                end
                return true
            end
            if anchor=='Capture##turfs' then group='Turf Capture' end
            if anchor=='Capture##points' then group='Point Capture' end
            local group_result={page=id,anchor=anchor,heading=group==page.title and page.title or page.title..'  /  '..group,items={}}
            local group_matches=matches(group)
            for i=3,#section do
                local label=section[i]
                if matches(label) or (not group_matches and matches(group..' '..label)) then
                    group_result.items[#group_result.items+1]=label
                end
            end
            if #group_result.items==0 and group_matches then group_result.items[1]=group end
            if #group_result.items>0 then results[#results+1]=group_result end
        end
    end
    return results
end
return S

end

package.preload['src.ui.SkinPicker'] = function()
local imgui=require('upmimgui')
local H=require('src.ui.Helpers')
local catalog=require('src.core.SkinCatalog')
local S={open=false,query='',textures={},selected={},ids={}}
function S:show(ids,on_done)
    self.open=true;self.query='';self.on_done=on_done;self.ids={};self.selected={}
    for _,id in ipairs(ids)do if not self.selected[id]then self.ids[#self.ids+1]=id;self.selected[id]=true end end
end
function S:toggle(id)
    if self.selected[id]then
        self.selected[id]=nil
        for i,n in ipairs(self.ids)do if n==id then table.remove(self.ids,i);break end end
    else self.selected[id]=true;self.ids[#self.ids+1]=id end
end
function S:texture(id)
    if self.textures[id]==nil then
        local folder=(id==1 or id==2) and 'skin-overrides/' or 'skins/'
        local ok,tex=pcall(imgui.CreateTextureFromFile,getWorkingDirectory()..'/resource/Leone Menu/'..folder..id..'.png')
        self.textures[id]=ok and tex or false
    end
    return self.textures[id]
end
function S:render()
    if not self.open then return end
    if not imgui.IsPopupOpen('Skin images')then imgui.OpenPopup('Skin images')end
    local display=imgui.GetIO().DisplaySize
    local width=math.min(1240,display.x-40)
    local height=math.min(1000,display.y-40)
    local columns=math.max(1,math.min(6,math.floor((width-36)/195)))
    imgui.SetNextWindowSize(imgui.ImVec2(width,height),imgui.Cond.Always)
    local flags=imgui.WindowFlags.NoResize+imgui.WindowFlags.NoScrollbar+imgui.WindowFlags.NoScrollWithMouse
    if imgui.BeginPopupModal('Skin images',nil,flags)then
        self.query=H.input('##skin_search',self.query,'Search skin ID',imgui.GetContentRegionAvail().x,3)
        local available=imgui.GetContentRegionAvail()
        imgui.BeginChild('skin_grid',imgui.ImVec2(0,math.max(80,available.y-124)),false)
        if imgui.BeginTable('skins',columns)then
            for _,s in ipairs(catalog)do
                if self.query=='' or tostring(s.id):find(self.query,1,true)then
                    imgui.TableNextColumn();imgui.PushID(s.id)
                    local visible=imgui.IsRectVisible(imgui.ImVec2(s.width,s.height))
                    if visible then self:texture(s.id) end
                    local origin=imgui.GetCursorScreenPos()
                    local size=imgui.ImVec2(s.width,s.height)
                    local finish=imgui.ImVec2(origin.x+size.x,origin.y+size.y)
                    imgui.InvisibleButton('##skin',size)
                    local hovered=imgui.IsItemHovered()
                    if imgui.IsItemClicked(0)then self:toggle(s.id)end
                    local draw=imgui.GetWindowDrawList()
                    if hovered or self.selected[s.id]then
                        draw:AddRectFilled(origin,finish,imgui.GetColorU32(imgui.ImVec4(.17,.25,.33,hovered and .32 or .22)),8)
                    end
                    if self.textures[s.id]then draw:AddImage(self.textures[s.id],origin,finish)end
                    if self.selected[s.id]then draw:AddRect(origin,finish,imgui.GetColorU32(H.color),8,0,2)end
                    local label='ID '..s.id
                    local text=imgui.CalcTextSize(label)
                    local at=imgui.ImVec2(origin.x+(size.x-text.x)/2,origin.y+(size.y-text.y)/2)
                    draw:AddRectFilled(imgui.ImVec2(at.x-7,at.y-4),imgui.ImVec2(at.x+text.x+7,at.y+text.y+4),imgui.GetColorU32(imgui.ImVec4(0,0,0,.65)),5)
                    draw:AddText(at,0xFFFFFFFF,label)
                    imgui.PopID()
                end
            end
            imgui.EndTable()
        end
        imgui.EndChild()
        imgui.Separator()
        imgui.BeginChild('selected_skin_ids',imgui.ImVec2(0,54),false)
        imgui.TextWrapped('Selected IDs: '..(#self.ids>0 and table.concat(self.ids,', ')or 'None'))
        imgui.EndChild()
        local done_width=200
        imgui.SetCursorPosX((imgui.GetWindowWidth()-done_width)/2)
        if imgui.AnimButton('Done',imgui.ImVec2(done_width,40))then
            self.on_done(self.ids);self.open=false;imgui.CloseCurrentPopup()
        end
        imgui.EndPopup()
    end
end
return S

end

package.preload['src.ui.Widgets'] = function()
-- Module: F:\2025\EDrive\dev\luapack\src\ui\Widgets.lua

local fa = require("fAwesome7")
local ffi = require("ffi")
local imgui = require("upmimgui")

local function ImGuiEnum(name)
    return setmetatable({ __name = name }, {
        __index = function(t, k)
            return imgui.lib[t.__name .. k]
        end
    })
end

imgui.DrawFlags = ImGuiEnum("ImDrawFlags_")
imgui.ChildFlags = ImGuiEnum("ImGuiChildFlags_")
imgui.TableFlags = ImGuiEnum("ImGuiTableFlags_")
imgui.TableColumnFlags = ImGuiEnum("ImGuiTableColumnFlags_")

local function show_cursor_on_hover(orig_func)
    return function(...)
        local result = orig_func(...)
        if imgui.IsItemHovered() then
            imgui.SetMouseCursor(imgui.MouseCursor.Hand)
        end
        return result
    end
end

imgui.Button = show_cursor_on_hover(imgui.Button)
imgui.SmallButton = show_cursor_on_hover(imgui.SmallButton)
imgui.InvisibleButton = show_cursor_on_hover(imgui.InvisibleButton)
imgui.Checkbox = show_cursor_on_hover(imgui.Checkbox)
imgui.Selectable = show_cursor_on_hover(imgui.Selectable)
imgui.ColorButton = show_cursor_on_hover(imgui.ColorButton)
imgui.ColorEdit4 = show_cursor_on_hover(imgui.ColorEdit4)
imgui.DragFloat = show_cursor_on_hover(imgui.DragFloat)
imgui.DragInt = show_cursor_on_hover(imgui.DragInt)
imgui.SliderInt = show_cursor_on_hover(imgui.SliderInt)
imgui.BeginCombo = show_cursor_on_hover(imgui.BeginCombo)

function imgui.ScaleValue(value)
    local font_factor = imgui.GetFontSize()
    return value * font_factor
end

function imgui.ScaleVec2(vec)
    return imgui.ImVec2(imgui.ScaleValue(vec.x), imgui.ScaleValue(vec.y))
end

function imgui.ToggleButtonWidth()
    local height = imgui.GetFrameHeight()
    local width = height * 2.7
    return width
end

function imgui.SemiCircularSlider(id, value, min, max, radius, format, tooltip, text, disabled)
    local style = imgui.GetStyle()
    local io = imgui.GetIO()

    radius = radius or (imgui.GetFontSize() * 3.2)
    format = format or ""
    disabled = disabled or false

    local angle_min, angle_max = math.pi * 0.75, math.pi * 2.25
    local arc_thickness = imgui.GetFontSize() * 0.3
    local knob_radius = imgui.GetFontSize() * 0.45

    local function normalize(val)
        return imgui.ImSaturate((val - min) / (max - min))
    end

    local storage = imgui.GetStateStorage()
    local angle_key = imgui.GetID(id .. "_angle")
    local normalized_key = imgui.GetID(id .. "_normalized")

    local normalized_value = normalize(value[0])
    local target_angle = angle_min + (angle_max - angle_min) * normalized_value
    local current_angle = storage:GetFloat(angle_key, target_angle)
    local current_normalized = storage:GetFloat(normalized_key, normalized_value)

    local label_height = text and imgui.CalcTextSize(text).y or 0
    local total_size = imgui.ImVec2(radius * 2, radius * 2 + label_height + 5)
    imgui.InvisibleButton("##" .. id, total_size)

    local is_active = imgui.IsItemActive() and not disabled
    local is_hovered = imgui.IsItemHovered() and not disabled

    local cursor_pos = imgui.GetItemRectMin()
    local center = imgui.ImVec2(cursor_pos.x + radius, cursor_pos.y + radius)
    local draw_list = imgui.GetWindowDrawList()

    local delta_time = io.DeltaTime
    local speed = is_active and 20.0 or 8.0
    local angle_diff = target_angle - current_angle

    local factor = imgui.ImSaturate(delta_time * speed)
    current_angle = current_angle + angle_diff * factor
    current_normalized = current_normalized + (normalized_value - current_normalized) * factor

    local segments = math.max(48, math.ceil(radius * 1.2))

    draw_list:PathArcTo(center, radius, angle_min, angle_max, segments)
    draw_list:PathStroke(imgui.GetColorU32(imgui.ImVec4(0.24, 0.24, 0.27, 1)), false, arc_thickness)

    if current_normalized > 0.01 then
        local filled_angle = current_angle
        local col = disabled and imgui.ImLerp(style.Colors[imgui.Col.SliderGrab], imgui.ImVec4(0, 0, 0, 1), 0.5)
            or style.Colors[imgui.Col.SliderGrab]
        draw_list:PathArcTo(center, radius, angle_min, filled_angle, segments)
        draw_list:PathStroke(imgui.GetColorU32(col), false, arc_thickness)
    end

    local knob_color = disabled and style.Colors[imgui.Col.TextDisabled]
        or (is_active and style.Colors[imgui.Col.SliderGrabActive] or style.Colors[imgui.Col.SliderGrab])
    local knob_pos = imgui.ImVec2(center.x + radius * math.cos(current_angle),
        center.y + radius * math.sin(current_angle))
    draw_list:AddCircleFilled(knob_pos, knob_radius, imgui.GetColorU32(knob_color), 12)

    local value_text = string.format("%d%s", value[0], format)
    local text_size = imgui.CalcTextSize(value_text)
    draw_list:AddText(imgui.ImVec2(center.x - text_size.x * 0.5, center.y - text_size.y * 0.5),
        imgui.GetColorU32(disabled and style.Colors[imgui.Col.TextDisabled] or style.Colors[imgui.Col.Text]),
        value_text)

    if text then
        local label_size = imgui.CalcTextSize(text)
        draw_list:AddText(imgui.ImVec2(cursor_pos.x + radius - label_size.x * 0.5,
                cursor_pos.y + radius * 2 + 5),
            imgui.GetColorU32(disabled and style.Colors[imgui.Col.TextDisabled] or style.Colors[imgui.Col.Text]),
            text)
    end

    if tooltip and is_hovered then
        imgui.BeginTooltip()
        imgui.Text(tooltip)
        imgui.EndTooltip()
    end

    if is_active and imgui.IsMouseDown(0) then
        local mouse = imgui.GetMousePos()
        local mouse_angle = math.atan2(mouse.y - center.y, mouse.x - center.x)

        if mouse_angle < 0 then
            mouse_angle = mouse_angle + 2 * math.pi
        end

        if mouse_angle < angle_min - math.pi * 0.25 then
            mouse_angle = mouse_angle + 2 * math.pi
        end

        if mouse_angle >= angle_min and mouse_angle <= angle_max then
            local new_norm = (mouse_angle - angle_min) / (angle_max - angle_min)
            value[0] = math.max(min, math.min(max, math.floor(min + (max - min) * new_norm + 0.5)))
            current_angle = mouse_angle
            current_normalized = new_norm
        end
    end

    storage:SetFloat(angle_key, current_angle)
    storage:SetFloat(normalized_key, current_normalized)

    return is_active
end

function imgui.Hint(str_id, hint)
    local animation_duration = 0.4
    local current_time = imgui.GetTime()
    local is_hovered = imgui.IsItemHovered()

    local storage = imgui.GetStateStorage()
    local start_time_key = imgui.GetID(str_id .. "_hint_start")
    local was_hovered_key = imgui.GetID(str_id .. "_was_hovered")

    local was_hovered = storage:GetBool(was_hovered_key, false)

    if is_hovered then
        local start_time = storage:GetFloat(start_time_key, -1)

        if not was_hovered or start_time == -1 then
            start_time = current_time
            storage:SetFloat(start_time_key, start_time)
        end

        local elapsed = current_time - start_time
        local alpha = math.min(elapsed / animation_duration, 1.0)

        if alpha > 0.01 then
            imgui.PushStyleVar_Float(imgui.StyleVar.Alpha, alpha)
            imgui.SetTooltip(hint)
            imgui.PopStyleVar()
        end
    end

    storage:SetBool(was_hovered_key, is_hovered)
end

function imgui.StatusDot(id, radius, selected)
    local cursor_pos = imgui.GetCursorScreenPos()
    local center = imgui.ImVec2(cursor_pos.x + radius, cursor_pos.y + radius)
    local style = imgui.GetStyle()

    local storage = imgui.GetStateStorage()
    local progress_key = imgui.GetID(id .. "_status_progress")

    local animation_progress = storage:GetFloat(progress_key, selected and 1.0 or 0.0)

    local target = selected and 1.0 or 0.0
    local animation_speed = 12.0
    local delta_time = imgui.GetIO().DeltaTime
    animation_progress = animation_progress +
        (target - animation_progress) * imgui.ImSaturate(delta_time * animation_speed)

    storage:SetFloat(progress_key, animation_progress)

    local icon = animation_progress > 0.5 and fa("CIRCLE_CHECK") or fa("CIRCLE_XMARK")
    local check_color = style.Colors[imgui.Col.CheckMark]
    local disabled_color = style.Colors[imgui.Col.TextDisabled]
    local status_color = imgui.ImLerp(disabled_color, check_color, animation_progress)

    local icon_size = imgui.CalcTextSize(icon)
    imgui.SetCursorScreenPos(imgui.ImVec2(center.x - icon_size.x / 2, center.y - icon_size.y / 2))
    imgui.TextColored(status_color, icon)

    imgui.SetCursorScreenPos(cursor_pos)
    if imgui.InvisibleButton(id, imgui.ImVec2(radius * 2, radius * 2)) then
        selected = not selected
    end

    imgui.SetCursorScreenPos(imgui.ImVec2(cursor_pos.x + radius * 2, cursor_pos.y))
    return selected
end

function imgui.PageButtonHeight()
    return imgui.GetFrameHeight() * 1.2
end

function imgui.PageButton(active, icon, label, button_width, status_opts, icon_box_color)
    local style = imgui.GetStyle()
    local button_height = imgui.PageButtonHeight()
    local rounding = style.FrameRounding

    local draw_list = imgui.GetWindowDrawList()
    local cursor_pos = imgui.GetCursorScreenPos()

    local str_id = label:match('##.+$') or label
    label = label:gsub('##.+$', '')

    local storage = imgui.GetStateStorage()
    local click_time_key = imgui.GetID(str_id .. "_click_time")
    local hover_start_key = imgui.GetID(str_id .. "_hover_start")

    local click_time = storage:GetFloat(click_time_key, 0.0)
    local hover_start = storage:GetFloat(hover_start_key, 0.0)

    local adjusted_button_width = button_width
    if status_opts then
        adjusted_button_width = button_width - 30
    end

    imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0, 0, 0, 0))
    imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(0, 0, 0, 0))
    imgui.PushStyleColor(imgui.Col.ButtonActive, imgui.ImVec4(0, 0, 0, 0))
    local clicked = imgui.InvisibleButton(str_id, imgui.ImVec2(adjusted_button_width, button_height))
    imgui.PopStyleColor(3)

    local is_hovered = imgui.IsItemHovered()
    if clicked and not active then
        click_time = os.clock()
        storage:SetFloat(click_time_key, click_time)
    end

    local anim_speed = 0.32
    local hover_progress = 0

    if is_hovered and hover_start <= 0 then
        hover_start = os.clock()
        storage:SetFloat(hover_start_key, hover_start)
    elseif not is_hovered and hover_start > 0 then
        hover_start = -os.clock()
        storage:SetFloat(hover_start_key, hover_start)
    end

    if hover_start > 0 then
        hover_progress = imgui.ImSaturate((os.clock() - hover_start) / anim_speed)
    elseif hover_start < 0 then
        hover_progress = imgui.ImSaturate(1 - (os.clock() + hover_start) / anim_speed)
        if hover_progress == 0 then
            hover_start = 0
            storage:SetFloat(hover_start_key, hover_start)
        end
    end

    local elapsed = os.clock() - click_time
    local active_alpha = imgui.ImSaturate(elapsed / 0.3) * 0.6

    local active_bg = imgui.ImVec4(
        style.Colors[imgui.Col.ButtonActive].x,
        style.Colors[imgui.Col.ButtonActive].y,
        style.Colors[imgui.Col.ButtonActive].z,
        imgui.ImSaturate(active_alpha)
    )
    local hover_bg = style.Colors[imgui.Col.ButtonHovered]
    local base_bg = active and active_bg or imgui.ImVec4(0, 0, 0, 0)
    local bg_color = active and base_bg or imgui.ImLerp(base_bg, hover_bg, hover_progress)

    if bg_color.w > 0 then
        draw_list:AddRectFilled(
            cursor_pos,
            imgui.ImVec2(cursor_pos.x + button_width, cursor_pos.y + button_height),
            imgui.ColorConvertFloat4ToU32(bg_color),
            rounding
        )
    end

    local icon_box_size = imgui.GetFontSize() * 1.5
    local icon_box_padding = style.FramePadding.x
    local icon_box_x = cursor_pos.x + icon_box_padding
    local icon_box_y = cursor_pos.y + (button_height - icon_box_size) * 0.5
    icon_box_color = icon_box_color or style.Colors[imgui.Col.ButtonActive]
    draw_list:AddRectFilled(
        imgui.ImVec2(icon_box_x, icon_box_y),
        imgui.ImVec2(icon_box_x + icon_box_size, icon_box_y + icon_box_size),
        imgui.ColorConvertFloat4ToU32(icon_box_color),
        style.FrameRounding * 0.75
    )

    local icon_size = imgui.CalcTextSize(icon)
    local icon_x = icon_box_x + (icon_box_size - icon_size.x) * 0.5
    local icon_y = icon_box_y + (icon_box_size - icon_size.y) * 0.5
    local text_color = imgui.GetColorU32(active and imgui.Col.Text or imgui.Col.TextDisabled)
    draw_list:AddText(imgui.ImVec2(icon_x, icon_y), text_color, icon)

    local text_size = imgui.CalcTextSize(label)
    local label_x = icon_box_x + icon_box_size + style.ItemSpacing.x
    local label_y = cursor_pos.y + (button_height - text_size.y) * 0.5

    draw_list:AddText(imgui.ImVec2(label_x, label_y), text_color, label)

    if status_opts then
        local dot_radius = imgui.GetFontSize() * 0.5
        local dot_x = cursor_pos.x + button_width - style.FramePadding.x - (dot_radius * 2)
        local dot_y = cursor_pos.y + (button_height / 2) - dot_radius

        local prev_cursor = imgui.GetCursorScreenPos()
        imgui.SetCursorScreenPos(imgui.ImVec2(dot_x, dot_y))

        local status_id = str_id .. "_status"
        local old_value = status_opts.value
        status_opts.value = imgui.StatusDot(status_id, dot_radius, status_opts.value)

        imgui.SetCursorScreenPos(prev_cursor)

        if status_opts.on_toggle and old_value ~= status_opts.value then
            status_opts.on_toggle(status_opts.value)
        end
    end

    return clicked
end

function imgui.Heading(text)
    local heading_size = imgui.GetFontSize() * 1.2
    imgui.PushFont(nil, heading_size)
    imgui.Text(text)
    imgui.PopFont()
end

function imgui.StyledInputText(id, value, hint, size, max_len, flags)

    flags = flags or 0
    value = value or ""
    max_len = max_len or 256

    local style = imgui.GetStyle()

    if #value > max_len then
        value = value:sub(1, max_len)
    end

    local buf_size = max_len + 1
    local buf = ffi.new("char[?]", buf_size, value)

    local min_width = imgui.GetFontSize() * 7.5
    local width = min_width
    if size then
        if size.x == -1 then
            width = imgui.GetContentRegionAvail().x
        else
            width = size.x
        end
    elseif hint then
        width = math.max(imgui.CalcTextSize(hint).x + style.FramePadding.x * 4, min_width)
    end

    imgui.PushItemWidth(width)
    local changed = imgui.InputTextWithHint("##" .. id, hint or "", buf, buf_size, flags)
    imgui.PopItemWidth()

    local out = ffi.string(buf)

    return out, changed
end

function imgui.DrawChild(name, content_callback, size)
    if imgui.BeforeSettingsSection then imgui.BeforeSettingsSection(name) end
    size = size or imgui.ImVec2(-1, 0)
    local style = imgui.GetStyle()

    local storage = imgui.GetStateStorage()
    local fade_key = imgui.GetID(name .. "_fade_alpha")
    local last_frame_key = imgui.GetID(name .. "_last_frame")

    local current_frame = imgui.GetFrameCount()
    local last_frame = storage:GetInt(last_frame_key, -1)
    local is_first_frame = (last_frame == -1) or (current_frame > last_frame + 1)

    storage:SetInt(last_frame_key, current_frame)

    local current_alpha = storage:GetFloat(fade_key, is_first_frame and 0.0 or 1.0)
    if is_first_frame then current_alpha = 0.0 end

    local target_alpha = 1.0
    local fade_speed = 4.0
    local delta_time = imgui.GetIO().DeltaTime

    current_alpha = current_alpha + (target_alpha - current_alpha) * imgui.ImSaturate(delta_time * fade_speed)
    storage:SetFloat(fade_key, current_alpha)

    imgui.PushStyleVar(imgui.StyleVar.Alpha, current_alpha)
    imgui.BeginChild(name, size, imgui.ChildFlags.AlwaysUseWindowPadding + imgui.ChildFlags.AutoResizeY, imgui.WindowFlags.NoScrollWithMouse + imgui.WindowFlags.NoScrollbar)

    local has_visible_heading = not name:match("^##(.+)$")
    if has_visible_heading then
        local display_name = name:match("^(.-)##") or name
        local available_width = imgui.GetContentRegionAvail().x

        local heading_font_size = imgui.GetFontSize() * 1.2
        imgui.PushFont(nil, heading_font_size)
        local text_size = imgui.CalcTextSize(display_name)
        imgui.PopFont()

        local padding = style.WindowPadding.y
        local rect_height = text_size.y + padding * 2

        local cursor_screen_pos = imgui.GetCursorScreenPos()
        local draw_list = imgui.GetWindowDrawList()
        draw_list:AddRectFilled(
            cursor_screen_pos,
            imgui.ImVec2(cursor_screen_pos.x + available_width, cursor_screen_pos.y + rect_height),
            imgui.GetColorU32(style.Colors[imgui.Col.ChildBg]),
            style.ChildRounding
        )

        local child_cursor_pos = imgui.GetCursorPos()
        imgui.SetCursorPos(imgui.ImVec2(
            child_cursor_pos.x + (available_width - text_size.x) * 0.5,
            child_cursor_pos.y + padding
        ))
        imgui.Heading(display_name)

        imgui.SetCursorPos(imgui.ImVec2(child_cursor_pos.x, child_cursor_pos.y + rect_height + padding))
    end

    content_callback(imgui.GetContentRegionAvail().x + style.WindowPadding.x)

    imgui.EndChild()
    imgui.PopStyleVar()
end

function imgui.DrawChildrenRow(children, spacing)
    local available_width = imgui.GetContentRegionAvail().x
    local style_spacing = imgui.GetStyle().ItemSpacing.x
    local total_spacing = (spacing or style_spacing) * (#children - 1)
    local remaining_width = available_width - total_spacing

    for i, child in ipairs(children) do
        local width = child.width or (remaining_width / #children)

        if i > 1 then
            imgui.SameLine()
            if spacing and spacing > 0 then
                imgui.SetCursorPosX(imgui.GetCursorPosX() + spacing - style_spacing)
            end
        end

        imgui.DrawChild(
            child.name,
            child.content_callback,
            imgui.ImVec2(width, 0)
        )
    end
end

function imgui.ToggleButton(str_id, state, text, disabled)
    local pos=imgui.GetCursorScreenPos()
    local h=imgui.GetFrameHeight();local w=h*2.7
    local draw=imgui.GetWindowDrawList()
    imgui.InvisibleButton(str_id,imgui.ImVec2(w,h))
    local clicked=imgui.IsItemClicked(0) and not disabled
    if clicked then state[0]=not state[0] end
    local on=state[0]
    local bg=on and imgui.ImVec4(30/255,51/255,72/255,1) or imgui.ImVec4(0.12,0.12,0.14,1)
    local border=on and imgui.ImVec4(0.5,0.64,0.77,1) or imgui.ImVec4(0.45,0.45,0.48,1)
    local ink=disabled and imgui.ImVec4(0.48,0.48,0.5,1) or imgui.ImVec4(1,1,1,1)
    draw:AddRectFilled(pos,imgui.ImVec2(pos.x+w,pos.y+h),imgui.GetColorU32(bg),h/2)
    draw:AddRect(pos,imgui.ImVec2(pos.x+w,pos.y+h),imgui.GetColorU32(border),h/2)
    local r=h*0.31
    local cx=on and (pos.x+w-h/2) or (pos.x+h/2)
    draw:AddCircleFilled(imgui.ImVec2(cx,pos.y+h/2),r,imgui.GetColorU32(ink),16)
    local label=on and 'ON' or 'OFF';local size=imgui.CalcTextSize(label)
    local tx=on and pos.x+h*0.34 or pos.x+h*1.1
    draw:AddText(imgui.ImVec2(tx,pos.y+(h-size.y)/2),imgui.GetColorU32(ink),label)
    if text then imgui.SameLine();imgui.Text(text) end
    return clicked
end

function imgui.SegmentedControl(name, items, selected_item_ptr, fixed_size, tooltips)
    local style = imgui.GetStyle()
    local draw_list = imgui.GetWindowDrawList()
    local colors = style.Colors
    local start_pos = imgui.GetCursorScreenPos()
    local item_height = fixed_size and fixed_size.y > 0 and fixed_size.y or (imgui.GetFrameHeight())

    local storage = imgui.GetStateStorage()
    local selected_pos_key = imgui.GetID(name .. "_selected_pos")
    local target_pos_key = imgui.GetID(name .. "_target_pos")

    local selected_pos = storage:GetFloat(selected_pos_key, 0.0)
    local target_pos = storage:GetFloat(target_pos_key, 0.0)

    local total_width = 0
    local item_widths = {}

    if fixed_size then

        local available_width = fixed_size.x == -1 and imgui.GetContentRegionAvail().x or fixed_size.x
        local item_width = available_width / #items

        for i = 1, #items do
            item_widths[i] = item_width
        end

        total_width = available_width
    else

        for i, item in ipairs(items) do
            local item_width = imgui.CalcTextSize(item).x + style.FramePadding.x * 2
            item_widths[i] = item_width
            total_width = total_width + item_width
        end
    end

    target_pos = 0
    for i = 1, selected_item_ptr[0] do
        target_pos = target_pos + (item_widths[i] or 0)
    end
    storage:SetFloat(target_pos_key, target_pos)

    local animation_speed = 12.0
    local delta_time = imgui.GetIO().DeltaTime
    selected_pos = selected_pos + (target_pos - selected_pos) * imgui.ImSaturate(delta_time * animation_speed)
    storage:SetFloat(selected_pos_key, selected_pos)

    local border_color = imgui.GetColorU32(colors[imgui.Col.Border])
    draw_list:AddRect(
        start_pos,
        imgui.ImVec2(start_pos.x + total_width, start_pos.y + item_height),
        border_color,
        style.FrameRounding,
        nil,
        math.max(style.FrameBorderSize, 1)
    )

    if selected_item_ptr[0] >= 0 and selected_item_ptr[0] < #items then
        local selected_width = item_widths[selected_item_ptr[0] + 1] or 0
        local selected_bg_min = imgui.ImVec2(start_pos.x + selected_pos, start_pos.y)
        local selected_bg_max = imgui.ImVec2(selected_bg_min.x + selected_width, start_pos.y + item_height)

        local rounding, flags = 0, nil
        if #items == 1 then
            rounding = style.FrameRounding
        elseif selected_item_ptr[0] == 0 then
            rounding, flags = style.FrameRounding, imgui.DrawFlags.RoundCornersLeft
        elseif selected_item_ptr[0] == #items - 1 then
            rounding, flags = style.FrameRounding, imgui.DrawFlags.RoundCornersRight
        end

        draw_list:AddRectFilled(
            selected_bg_min,
            selected_bg_max,
            imgui.GetColorU32(colors[imgui.Col.Button]),
            rounding,
            flags
        )
    end

    local current_pos = start_pos
    for index, item in ipairs(items) do
        local item_width = item_widths[index]

        local hover_alpha_key = imgui.GetID(name .. "_hover_alpha_" .. index)
        local hover_target_key = imgui.GetID(name .. "_hover_target_" .. index)

        local hover_alpha = storage:GetFloat(hover_alpha_key, 0.0)
        local hover_target = storage:GetFloat(hover_target_key, 0.0)

        imgui.SetCursorScreenPos(current_pos)
        if imgui.InvisibleButton('##selector_' .. name .. '_' .. index, imgui.ImVec2(item_width, item_height)) then
            selected_item_ptr[0] = index - 1
        end

        local is_selected = selected_item_ptr[0] == index - 1
        local is_hovered = imgui.IsItemHovered()
        if is_hovered and tooltips and tooltips[index] then imgui.SetTooltip('%s',tooltips[index]) end

        hover_target = (is_hovered and not is_selected) and 1.0 or 0.0
        hover_alpha = hover_alpha + (hover_target - hover_alpha) * 8.0 * delta_time

        storage:SetFloat(hover_alpha_key, hover_alpha)
        storage:SetFloat(hover_target_key, hover_target)

        if not is_selected and hover_alpha > 0.01 then
            local base_color = colors[imgui.Col.FrameBg]
            local hover_color = colors[imgui.Col.ButtonHovered]
            local hover_bg_color = imgui.ImVec4(
                base_color.x + (hover_color.x - base_color.x) * hover_alpha,
                base_color.y + (hover_color.y - base_color.y) * hover_alpha,
                base_color.z + (hover_color.z - base_color.z) * hover_alpha,
                base_color.w + (hover_color.w - base_color.w) * hover_alpha
            )

            local rounding, flags = 0, nil
            if index == 1 and index == #items then
                rounding = style.FrameRounding
            elseif index == 1 then
                rounding, flags = style.FrameRounding, imgui.DrawFlags.RoundCornersLeft
            elseif index == #items then
                rounding, flags = style.FrameRounding, imgui.DrawFlags.RoundCornersRight
            end

            local item_rect_max = imgui.ImVec2(current_pos.x + item_width, current_pos.y + item_height)
            draw_list:AddRectFilled(current_pos, item_rect_max, imgui.GetColorU32(hover_bg_color), rounding, flags)
        end

        if index > 1 then
            local y_offset = style.CellPadding.y
            local separator_color = imgui.GetColorU32(colors[imgui.Col.Border])
            local border_width = math.max(style.FrameBorderSize, 1)
            draw_list:AddLine(
                imgui.ImVec2(current_pos.x, current_pos.y + y_offset),
                imgui.ImVec2(current_pos.x, current_pos.y + item_height - y_offset),
                separator_color,
                border_width
            )
        end

        local text_size = imgui.CalcTextSize(item)
        local text_pos = imgui.ImVec2(
            current_pos.x + (item_width - text_size.x) * 0.5,
            current_pos.y + (item_height - text_size.y) * 0.5
        )

        local text_color = is_selected and colors[imgui.Col.Text] or
            (hover_alpha > 0.01 and
                imgui.ImLerp(colors[imgui.Col.TextDisabled], colors[imgui.Col.Text], hover_alpha) or
                colors[imgui.Col.TextDisabled])

        draw_list:AddText(text_pos, imgui.GetColorU32(text_color), item)
        current_pos.x = current_pos.x + item_width
    end
end

function imgui.DataTable(id, options)

    if not imgui._datatable_strings then
        imgui._datatable_strings = {}
    end
    local string_storage = imgui._datatable_strings

    local storage = imgui.GetStateStorage()
    local sort_column_key = imgui.GetID(id .. "_sort_column")
    local sort_ascending_key = imgui.GetID(id .. "_sort_ascending")
    local current_page_key = imgui.GetID(id .. "_current_page")

    local sort_column = storage:GetInt(sort_column_key, -1)
    local sort_ascending = storage:GetInt(sort_ascending_key, 1) == 1
    local current_page = storage:GetInt(current_page_key, 1)

    local column_filters = {}
    local has_column_filters = false

    for _, column in ipairs(options.columns) do
        if column.filterable then
            has_column_filters = true
            local filter_key = id .. "_filter_" .. column.key
            column_filters[column.key] = string_storage[filter_key] or ""
        end
    end

    local data_changed = false

    if has_column_filters then
        if imgui.AnimButton(fa("FILTER") .. " Filters") then
            imgui.OpenPopup("FILTER:" .. id)
        end

        if imgui.BeginPopup("FILTER:" .. id) then
            imgui.Text("Column Filters")
            imgui.Separator()

            for _, column in ipairs(options.columns) do
                if column.filterable then
                    local filter_text, filter_changed = imgui.StyledInputText(
                        "##filter_" .. column.key,
                        column_filters[column.key],
                        "Filter by " .. column.label:lower(),
                        imgui.ImVec2(300, 0)
                    )
                    if filter_changed then
                        column_filters[column.key] = filter_text
                        local filter_key = id .. "_filter_" .. column.key
                        string_storage[filter_key] = filter_text
                        current_page = 1
                        storage:SetInt(current_page_key, current_page)
                    end
                end
            end

            imgui.Separator()
            if imgui.AnimButton("Clear All Filters", imgui.ImVec2(-1, 0)) then
                for _, column in ipairs(options.columns) do
                    if column.filterable then
                        column_filters[column.key] = ""
                        local filter_key = id .. "_filter_" .. column.key
                        string_storage[filter_key] = ""
                    end
                end
                current_page = 1
                storage:SetInt(current_page_key, current_page)
            end

            imgui.EndPopup()
        end

        imgui.Separator()
    end

    local display_data = {}
    for i, row in ipairs(options.data) do
        local include_row = true

        for _, column in ipairs(options.columns) do
            if column.filterable and column_filters[column.key] ~= "" then
                local value = row[column.key] or ""
                local display_value = column.format and column.format(value, row) or tostring(value)
                local filter_text = string.lower(column_filters[column.key])
                local search_text = string.lower(display_value)

                if not string.find(search_text, filter_text, 1, true) then
                    include_row = false
                    break
                end
            end
        end

        if include_row then
            table.insert(display_data, { data = row, original_index = i })
        end
    end

    if sort_column >= 0 and sort_column < #options.columns then
        local sort_key = options.columns[sort_column + 1].key
        table.sort(display_data, function(a, b)
            local val_a, val_b = a.data[sort_key], b.data[sort_key]

            if val_a == nil and val_b == nil then
                return false
            elseif val_a == nil then
                return not sort_ascending
            elseif val_b == nil then
                return sort_ascending
            end

            local num_a, num_b = tonumber(val_a), tonumber(val_b)
            if num_a and num_b then
                if sort_ascending then
                    return num_a < num_b
                else
                    return num_a > num_b
                end
            end

            local str_a, str_b = tostring(val_a):lower(), tostring(val_b):lower()
            if sort_ascending then
                return str_a < str_b
            else
                return str_a > str_b
            end
        end)
    end

    local page_size = options.page_size or 10
    local total_pages = math.ceil(#display_data / page_size)

    local table_flags = imgui.TableFlags.RowBg + imgui.TableFlags.Resizable + imgui.TableFlags.ScrollY
    if options.sortable ~= false then
        table_flags = table_flags + imgui.TableFlags.Sortable
    end

    local column_count = #options.columns
    if options.buttons and #options.buttons > 0 then
        column_count = column_count + 1
    end

    local table_height = imgui.GetFrameHeight() * (page_size + 2)

    if imgui.BeginTable(id .. "_table", column_count, table_flags, imgui.ImVec2(0, table_height)) then
        for _, column in ipairs(options.columns) do
            local column_flags = imgui.TableColumnFlags.WidthStretch
            if not column.sortable then
                column_flags = column_flags + imgui.TableColumnFlags.NoSort
            end

            local column_weight = column.width or 1.0
            imgui.TableSetupColumn(column.label, column_flags, column_weight)
        end

        if options.buttons and #options.buttons > 0 then
            local action_width = math.max(#options.buttons * 35 + 20, 100)
            imgui.TableSetupColumn("Actions", imgui.TableColumnFlags.WidthFixed + imgui.TableColumnFlags.NoSort,
                action_width)
        end

        imgui.TableHeadersRow()

        local sort_specs = imgui.TableGetSortSpecs()
        if sort_specs and sort_specs.SpecsDirty then
            if sort_specs.SpecsCount > 0 then
                local spec = sort_specs.Specs[0]
                local col = spec.ColumnIndex
                local sort_dir = spec.SortDirection or 1

                sort_column = col
                sort_ascending = sort_dir == 1
                storage:SetInt(sort_column_key, sort_column)
                storage:SetInt(sort_ascending_key, sort_ascending and 1 or 0)
            else
                sort_column = -1
                storage:SetInt(sort_column_key, sort_column)
            end
            sort_specs.SpecsDirty = false
        end

        if current_page > total_pages then
            current_page = math.max(1, total_pages)
            storage:SetInt(current_page_key, current_page)
        end

        local start_idx = (current_page - 1) * page_size + 1
        local end_idx = math.min(start_idx + page_size - 1, #display_data)

        if #display_data > 0 and start_idx <= #display_data then
            for idx = start_idx, end_idx do
                local row_entry = display_data[idx]
                if not row_entry then break end

                local original_idx = row_entry.original_index
                local row_data = row_entry.data

                imgui.TableNextRow()

                for i, column in ipairs(options.columns) do
                    imgui.TableNextColumn()
                    local value = row_data[column.key] or ""
                    local display_value = column.format and column.format(value, row_data) or tostring(value)
                    imgui.Text(display_value)
                end

                if options.buttons and #options.buttons > 0 then
                    imgui.TableNextColumn()

                    for j, button in ipairs(options.buttons) do
                        local visible = not button.visible or button.visible(row_data, original_idx)

                        if visible then
                            if j > 1 then imgui.SameLine() end

                            if button.color then
                                imgui.PushStyleColor(imgui.Col.Button, button.color)
                                imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(
                                    button.color.x * 1.1, button.color.y * 1.1, button.color.z * 1.1, button.color.w
                                ))
                                imgui.PushStyleColor(imgui.Col.ButtonActive, imgui.ImVec4(
                                    button.color.x * 0.9, button.color.y * 0.9, button.color.z * 0.9, button.color.w
                                ))
                            end

                            local button_text = button.label
                            if button.icon then
                                button_text = button.icon
                                if button.label and button.label ~= "" then
                                    button_text = button_text .. " " .. button.label
                                end
                            end

                            local default_button_size = imgui.ImVec2(imgui.GetFontSize() * 1.5, 0)
                            local button_size = button.size or default_button_size
                            local button_id = button_text .. "##" .. id .. "_btn_" .. j .. "_" .. original_idx

                            if imgui.AnimButton(button_id, button_size) then
                                button.callback(row_data, original_idx)
                                data_changed = true
                            end

                            if button.color then
                                imgui.PopStyleColor(3)
                            end
                        end
                    end
                end
            end
        end

        imgui.EndTable()
    end

    if total_pages > 0 then
        imgui.Separator()
        imgui.AlignTextToFramePadding()
        imgui.TextColored(imgui.ImVec4(0.4, 0.7, 1.0, 1.0),
            string.format("Page %d of %d (%d total rows)", current_page, total_pages, #display_data))
    end

    if total_pages > 1 then
        imgui.SameLine()

        local pagination_buttons = {
            { "<<", 1,                current_page > 1 },
            { "<",  current_page - 1, current_page > 1 },
            { ">",  current_page + 1, current_page < total_pages },
            { ">>", total_pages,      current_page < total_pages }
        }

        local pagination_button_size = imgui.ImVec2(imgui.GetFontSize() * 2, 0)

        for i, btn in ipairs(pagination_buttons) do
            local label, target_page, enabled = btn[1], btn[2], btn[3]

            if enabled and imgui.AnimButton(label .. "##" .. id, pagination_button_size) then
                current_page = target_page
                storage:SetInt(current_page_key, current_page)
            elseif not enabled then
                imgui.PushStyleVar(imgui.StyleVar.Alpha, 0.5)
                imgui.AnimButton(label .. "##" .. id .. "_disabled", pagination_button_size)
                imgui.PopStyleVar()
            end

            if i < #pagination_buttons then
                imgui.SameLine()
            end
        end
    end
    return data_changed
end

function imgui.AnimButton(label, size)
    local duration = { 1.0, 0.3 }

    local cols = {
        default = imgui.ImVec4(imgui.GetStyle().Colors[imgui.Col.Button]),
        hovered = imgui.ImVec4(imgui.GetStyle().Colors[imgui.Col.ButtonHovered]),
        active  = imgui.ImVec4(imgui.GetStyle().Colors[imgui.Col.ButtonActive])
    }

    local storage = imgui.GetStateStorage()
    local color_x_key = imgui.GetID(label .. "_current_angle")
    local color_y_key = imgui.GetID(label .. "_current_angle_y")
    local color_z_key = imgui.GetID(label .. "_current_angle_z")
    local color_w_key = imgui.GetID(label .. "_current_angle_w")
    local clicked_start_key = imgui.GetID(label .. "_clicked_start")
    local clicked_end_key = imgui.GetID(label .. "_clicked_end")
    local hovered_cur_key = imgui.GetID(label .. "_hovered_cur")
    local hovered_old_key = imgui.GetID(label .. "_hovered_old")
    local hovered_clock_key = imgui.GetID(label .. "_hovered_clock")

    local color = imgui.ImVec4(
        storage:GetFloat(color_x_key, cols.default.x),
        storage:GetFloat(color_y_key, cols.default.y),
        storage:GetFloat(color_z_key, cols.default.z),
        storage:GetFloat(color_w_key, cols.default.w)
    )

    local clicked_start = storage:GetFloat(clicked_start_key, -1)
    local clicked_end = storage:GetFloat(clicked_end_key, -1)
    local hovered_cur = storage:GetInt(hovered_cur_key, 0) == 1
    local hovered_old = storage:GetInt(hovered_old_key, 0) == 1
    local hovered_clock = storage:GetFloat(hovered_clock_key, -1)

    if clicked_start ~= -1 and clicked_end ~= -1 then
        if os.clock() - clicked_start <= duration[2] then
            local t = math.min((os.clock() - clicked_start) / duration[2], 1.0)
            color = imgui.ImLerp(color, cols.active, t)
        elseif os.clock() - clicked_end <= duration[2] then
            local t = math.min((os.clock() - clicked_end) / duration[2], 1.0)
            local target = hovered_cur and cols.hovered or cols.default
            color = imgui.ImLerp(color, target, t)
        else

            storage:SetFloat(clicked_start_key, -1)
            storage:SetFloat(clicked_end_key, -1)
        end
    else

        if hovered_clock ~= -1 then
            if os.clock() - hovered_clock <= duration[1] then
                local t = math.min((os.clock() - hovered_clock) / duration[1], 1.0)
                local target = hovered_cur and cols.hovered or cols.default
                color = imgui.ImLerp(color, target, t)
            else
                color = hovered_cur and cols.hovered or cols.default
            end
        end
    end

    imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(color))
    imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(color))
    imgui.PushStyleColor(imgui.Col.ButtonActive, imgui.ImVec4(color))
    local result = imgui.Button(label, size or imgui.ImVec2(0, 0))
    imgui.PopStyleColor(3)

    if result then
        storage:SetFloat(clicked_start_key, os.clock())
        storage:SetFloat(clicked_end_key, os.clock() + duration[2])
    end

    local new_hovered_cur = imgui.IsItemHovered()
    if hovered_old ~= new_hovered_cur then
        storage:SetInt(hovered_old_key, new_hovered_cur and 1 or 0)
        storage:SetFloat(hovered_clock_key, os.clock())
    end
    storage:SetInt(hovered_cur_key, new_hovered_cur and 1 or 0)

    storage:SetFloat(color_x_key, color.x)
    storage:SetFloat(color_y_key, color.y)
    storage:SetFloat(color_z_key, color.z)
    storage:SetFloat(color_w_key, color.w)

    return result
end

end

package.preload['src.utils.AsyncHttpRequest'] = function()
-- Sputnik asynchronous request API, using Windows' certificate-validated HTTPS.
local effil=require('effil')
local A={};A.__index=A
function A:new(method,url,args,timeout,poll_externally,stream)
    local self=setmetatable({resolve=function() end,reject=function() end,finish=function() end,
        started=os.time(),timeout=timeout or 20},A)
    self.task=effil.thread(function(url,stream)
        local ffi=require('ffi')
        ffi.cdef[[
        int __stdcall MultiByteToWideChar(unsigned int,unsigned long,const char*,int,unsigned short*,int);
        void* __stdcall WinHttpOpen(const unsigned short*,unsigned long,const unsigned short*,const unsigned short*,unsigned long);
        void* __stdcall WinHttpConnect(void*,const unsigned short*,unsigned short,unsigned long);
        void* __stdcall WinHttpOpenRequest(void*,const unsigned short*,const unsigned short*,const unsigned short*,const unsigned short*,const unsigned short**,unsigned long);
        int __stdcall WinHttpSetTimeouts(void*,int,int,int,int);
        int __stdcall WinHttpSendRequest(void*,const unsigned short*,unsigned long,void*,unsigned long,unsigned long,uintptr_t);
        int __stdcall WinHttpReceiveResponse(void*,void*);
        int __stdcall WinHttpQueryHeaders(void*,unsigned long,const unsigned short*,void*,unsigned long*,unsigned long*);
        int __stdcall WinHttpReadData(void*,void*,unsigned long,unsigned long*);
        int __stdcall WinHttpCloseHandle(void*);
        int __stdcall WinHttpSetOption(void*,unsigned long,void*,unsigned long);
        void* __stdcall WinHttpWebSocketCompleteUpgrade(void*,uintptr_t);
        unsigned long __stdcall WinHttpWebSocketReceive(void*,void*,unsigned long,unsigned long*,int*);
        ]]
        local w=ffi.load('winhttp');local k=ffi.load('kernel32')
        local function wide(s) local n=k.MultiByteToWideChar(65001,0,s,#s,nil,0);local b=ffi.new('unsigned short[?]',n+1);k.MultiByteToWideChar(65001,0,s,#s,b,n);return b end
        local host,route=url:match('^https://([^/]+)(/.*)$')
        if not host or host:find('[^%w.%-]') then return false,'Invalid HTTPS URL' end
        local handles={}
        local function close() for i=#handles,1,-1 do w.WinHttpCloseHandle(handles[i]) end end
        local ok,result=pcall(function()
            local session=w.WinHttpOpen(wide('LeoneMenu/1.0'),0,nil,nil,0);assert(session~=nil,'WinHTTP unavailable');handles[#handles+1]=session
            w.WinHttpSetTimeouts(session,5000,5000,10000,10000)
            local conn=w.WinHttpConnect(session,wide(host),443,0);assert(conn~=nil,'Connection failed');handles[#handles+1]=conn
            local req=w.WinHttpOpenRequest(conn,wide('GET'),wide(route),nil,nil,nil,0x00800000);assert(req~=nil,'Request failed');handles[#handles+1]=req
            if stream then
                assert(w.WinHttpSetOption(req,114,nil,0)~=0,'WebSocket upgrade unavailable')
                if stream.stop then return end
            end
            assert(w.WinHttpSendRequest(req,nil,0,nil,0,0,0)~=0,'HTTPS send failed')
            assert(w.WinHttpReceiveResponse(req,nil)~=0,'HTTPS receive failed')
            local status=ffi.new('unsigned long[1]');local size=ffi.new('unsigned long[1]',4)
            assert(w.WinHttpQueryHeaders(req,0x20000013,nil,status,size,nil)~=0,'No HTTP status')
            local buf=ffi.new('char[32768]');local read=ffi.new('unsigned long[1]');local chunks={};local total=0
            if stream then
                assert(status[0]==101,'WebSocket refused')
                local socket=w.WinHttpWebSocketCompleteUpgrade(req,0)
                assert(socket~=nil,'WebSocket upgrade failed')
                w.WinHttpCloseHandle(table.remove(handles))
                handles[#handles+1]=socket
                w.WinHttpSetOption(socket,115,ffi.new('unsigned long[1]',200),4) -- short close timeout
                local kind=ffi.new('int[1]')
                stream.handle:push(tonumber(ffi.cast('uintptr_t',socket)))
                stream.opened=true
                while not stream.stop do
                    if w.WinHttpWebSocketReceive(socket,buf,32768,read,kind)~=0 then break end
                    if kind[0]~=2 and kind[0]~=3 then break end
                    total=total+tonumber(read[0])
                    if total>65536 then break end
                    chunks[#chunks+1]=ffi.string(buf,read[0])
                    if kind[0]==2 then
                        stream.latest=table.concat(chunks)
                        chunks={};total=0
                    end
                end
                return
            end
            repeat
                assert(w.WinHttpReadData(req,buf,32768,read)~=0,'HTTPS read failed')
                total=total+tonumber(read[0]);assert(total<=4194304,'Response exceeds 4 MB')
                chunks[#chunks+1]=ffi.string(buf,read[0])
            until read[0]==0
            return {status_code=tonumber(status[0]),text=table.concat(chunks)}
        end)
        -- Wait for any concurrent shutdown to return the handle before freeing it.
        if stream and stream.opened then stream.handle:pop() end
        close();return ok,result
    end)(url,stream)
    if not poll_externally then
        lua_thread.create(function()
            while not self:poll() do wait(20) end
        end)
    end
    return self
end
function A.watch(url)
    local stream=effil.table()
    stream.handle=effil.channel(1)
    local request=A:new('GET',url,nil,nil,true,stream)
    local last
    return {
        poll=function()
            local status=request.task:status()
            local data=stream.latest
            if data==last then data=nil else last=data end
            return data,status=='completed' or status=='failed' or status=='canceled'
        end,
        stop=function()
            stream.stop=true
            local h=stream.handle:pop(0)
            if not h then return end
            local ffi=require('ffi')
            pcall(ffi.cdef,'unsigned long __stdcall WinHttpWebSocketClose(void*,unsigned short,void*,unsigned long);')
            pcall(function() ffi.load('winhttp').WinHttpWebSocketClose(ffi.cast('void*',h),1000,nil,0) end)
            stream.handle:push(h)
        end
    }
end
function A:poll()
    local task=self.task
    if not task then return true end
    local ok,status=pcall(task.status,task)
    if ok and status=='completed' then
        self.task=nil
        local read,success,response=pcall(task.get,task)
        if read and success then self.resolve(response) else self.reject(tostring(response or success)) end
    elseif not ok or status=='failed' or status=='canceled' or os.time()-self.started>self.timeout then
        self.task=nil
        pcall(task.cancel,task)
        self.reject('HTTPS request failed or timed out')
    else
        return false
    end
    self.finish()
    return true
end
function A:then_(f) self.resolve=f;return self end
function A:catch(f) self.reject=f;return self end
function A:finally(f) self.finish=f;return self end
return A

end

package.preload['src.utils.Browser'] = function()
local ffi=require('ffi')

return function(url)
    pcall(ffi.cdef,'void* __stdcall ShellExecuteA(void*,const char*,const char*,const char*,const char*,int);')
    local result=ffi.load('shell32').ShellExecuteA(nil,'open',url,nil,nil,1)
    return tonumber(ffi.cast('intptr_t',result))>32
end

end

package.preload['src.utils.ElementRealigner'] = function()
-- Module: F:\2025\EDrive\dev\luapack\src\utils\ElementRealigner.lua

local imgui = require("upmimgui")

local MainWindow = require("src.ui.MainWindow")

local _realigner_state = {
    is_realigning = imgui.new.bool(false),
    update_callback = nil,
    frame = nil,
    preview = nil,
    started = 0,
    options = nil,
    wheel = 0,
    cancel = false,
}

local function _get_normalized_cursor()
    local cursor = imgui.GetMousePos()
    local display_size = imgui.GetIO().DisplaySize
    if display_size.x<=0 or display_size.y<=0 then return nil end
    return math.max(0,math.min(0.98,cursor.x / display_size.x)), math.max(0,math.min(0.98,cursor.y / display_size.y))
end

local function _complete_realignment(commit)
    local options=_realigner_state.options
    _realigner_state.is_realigning[0] = false
    _realigner_state.update_callback = nil
    _realigner_state.preview = nil
    _realigner_state.options=nil
    _realigner_state.wheel=0
    _realigner_state.cancel=false
    if not commit and options and options.on_cancel then options.on_cancel() end
    MainWindow:show()
    if commit then save_config() end
end

local function _initialize_frame()
    if _realigner_state.frame then return end

    _realigner_state.frame = imgui.OnFrame(
        function() return _realigner_state.is_realigning[0] end,
        function()
            if _realigner_state.cancel then _complete_realignment(false);return end
            local options=_realigner_state.options
            local wheel=_realigner_state.wheel
            local steps=wheel>=0 and math.floor(wheel) or math.ceil(wheel)
            _realigner_state.wheel=wheel-steps
            if steps~=0 and options and options.on_resize then options.on_resize(steps) end
            local normalized_x, normalized_y = _get_normalized_cursor()

            if normalized_x and _realigner_state.update_callback then
                _realigner_state.update_callback(normalized_x, normalized_y)
            end

            if os.clock()-_realigner_state.started>0.15 and imgui.IsMouseClicked(0, false) then
                _complete_realignment(true)
            end
        end
    )
    _realigner_state.frame.LockPlayer = true
end

_initialize_frame()

-- Match alist's wheel accumulation and consume both Escape transitions.
local escape_down=false
addEventHandler('onWindowMessage',function(message,key)
    if message==0x20A and _realigner_state.is_realigning[0]
        and _realigner_state.options and _realigner_state.options.on_resize then
        local delta=math.floor(key/65536)%65536
        if delta>=32768 then delta=delta-65536 end
        _realigner_state.wheel=_realigner_state.wheel+delta/120
        consumeWindowMessage(true,true)
    elseif key==0x1B then
        if (message==0x100 or message==0x104) and (_realigner_state.is_realigning[0] or escape_down) then
            _realigner_state.cancel=true;escape_down=true
            consumeWindowMessage(true,true)
        elseif (message==0x101 or message==0x105) and escape_down then
            escape_down=false;consumeWindowMessage(true,true)
        end
    end
end)

local ElementRealigner = {}

function ElementRealigner:realign_element(on_update, options)
    if _realigner_state.is_realigning[0] then
        _complete_realignment(false)
    end

    _realigner_state.started = os.clock()
    _realigner_state.preview = options and options.preview
    _realigner_state.options=options
    _realigner_state.wheel=0
    _realigner_state.cancel=false
    _realigner_state.update_callback = on_update
    _realigner_state.is_realigning[0] = true
    MainWindow:hide()
end

function ElementRealigner:is_preview(tag)
    return _realigner_state.is_realigning[0] and _realigner_state.preview==tag
end
function ElementRealigner:is_active()return _realigner_state.is_realigning[0] end
return ElementRealigner

end

package.preload['src.utils.Player'] = function()
-- Module: F:\2025\EDrive\dev\luapack\src\utils\Player.lua

local Player = {}
Player.VEST_RANGE = 6

function Player:resolve_player_id(args,quiet)
    local players={}
    for id=0,sampGetMaxPlayerId(false) do
        if sampIsPlayerConnected(id) then players[#players+1]={id=id,name=sampGetPlayerNickname(id)} end
    end
    local found=require('src.core.Rules').matches(args,players)
    if #found==1 then return found[1].id end
    if not quiet then
        if #found==0 then msg("Player isn't logged in or ID/name is wrong, try again")
        else
            msg('Several players match that name. Use their ID:')
            for _,p in ipairs(found) do msg(string.format('%s ({1E3348}%d{FFFFFF})',p.name:gsub('_',' '),p.id)) end
        end
    end
    return nil
end

function Player:get_closest_player_id(max_distance, filters)
    local closest_id, closest_distance = nil, max_distance
    local l_px, l_py, l_pz = getCharCoordinates(PLAYER_PED)
    for i = 0, sampGetMaxPlayerId(true) do
        local ok, ped = sampGetCharHandleBySampPlayerId(i)
        if ok then
            local passed = true
            if filters then
                for _, filter in ipairs(filters) do
                    if not filter(i, ped) then
                        passed = false
                        break
                    end
                end
            end
            if passed then
                local px, py, pz = getCharCoordinates(ped)
                if is_within_distance_3d(px, py, pz, l_px, l_py, l_pz, closest_distance) then
                    local dx = px - l_px
                    local dy = py - l_py
                    local dz = pz - l_pz
                    local dist = math.sqrt(dx * dx + dy * dy + dz * dz)

                    if closest_id == nil or dist < closest_distance then
                        closest_id = i
                        closest_distance = dist
                    end
                end
            end
        end
    end
    return closest_id ~= nil, closest_id
end

function Player:get_player_id_by_name(player_name)
    local local_player, my_id = sampGetPlayerIdByCharHandle(PLAYER_PED)

    if local_player and player_name == sampGetPlayerNickname(my_id) then
        return my_id
    end

    for player_id = 0, sampGetMaxPlayerId(false) do
        if sampIsPlayerConnected(player_id) then
            local name = sampGetPlayerNickname(player_id)
            if name == player_name then
                return player_id
            end
        end
    end
    return nil
end

function Player:is_on_admin_duty()
    local my_id = select(2, sampGetPlayerIdByCharHandle(PLAYER_PED))
    local nickname = sampGetPlayerNickname(my_id)

    return not nickname:find("_")
end

function Player:is_valid_samp_name(name)
    local len = #name
    return len >= 3 and len <= 24
        and not name:find("%s")
        and name:find("_")
        and name:match("^[A-Za-z0-9_.]+$")
end

return Player

end

package.preload['src.utils.UpdateFiles'] = function()
local ffi = require('ffi')
local Files = {}

function Files.path(p)
    if p:match('^%a:[/\\]') then return p end
    return getWorkingDirectory() .. '/' .. p
end
function Files.write(path, text)
    path=Files.path(path)
    local tmp=path..'.tmp'
    local f,err=io.open(tmp,'wb'); if not f then return false,err end
    local ok,why=f:write(text); f:close()
    if not ok then return false,why end
    local check=io.open(tmp,'rb'); if not check then return false,'Cannot verify temporary file' end
    local same=check:read('*a')==text; check:close()
    if not same then return false,'Temporary file differs' end
    -- Windows atomic replacement with write-through; old file remains intact on failure.
    pcall(ffi.cdef,'int __stdcall MoveFileExA(const char*,const char*,unsigned long);')
    if ffi.load('kernel32').MoveFileExA(tmp,path,9)==0 then return false,'Atomic replacement failed' end
    return true
end
function Files.read(path)
    local f=io.open(Files.path(path),'rb'); if not f then return nil end
    local s=f:read('*a');f:close();return s
end

function Files.sha256(text)
    pcall(ffi.cdef,[[
        int __stdcall CryptAcquireContextA(uintptr_t*,const char*,const char*,unsigned long,unsigned long);
        int __stdcall CryptCreateHash(uintptr_t,unsigned int,uintptr_t,unsigned long,uintptr_t*);
        int __stdcall CryptHashData(uintptr_t,const unsigned char*,unsigned long,unsigned long);
        int __stdcall CryptGetHashParam(uintptr_t,unsigned long,unsigned char*,unsigned long*,unsigned long);
        int __stdcall CryptDestroyHash(uintptr_t);
        int __stdcall CryptReleaseContext(uintptr_t,unsigned long);
    ]])
    local a=ffi.load('advapi32');local ctx=ffi.new('uintptr_t[1]');local hash=ffi.new('uintptr_t[1]')
    if a.CryptAcquireContextA(ctx,nil,nil,24,0xF0000000)==0 then return nil end
    if a.CryptCreateHash(ctx[0],0x800c,0,0,hash)==0 then a.CryptReleaseContext(ctx[0],0);return nil end
    local digest=ffi.new('unsigned char[32]');local size=ffi.new('unsigned long[1]',32)
    local ok=a.CryptHashData(hash[0],ffi.cast('const unsigned char*',text),#text,0)~=0 and a.CryptGetHashParam(hash[0],2,digest,size,0)~=0
    a.CryptDestroyHash(hash[0]);a.CryptReleaseContext(ctx[0],0)
    if not ok then return nil end
    local out={};for i=0,31 do out[#out+1]=string.format('%02x',digest[i]) end
    return table.concat(out)
end

return Files

end

package.preload['src.utils.ZoneManager'] = function()
-- Module: F:\2025\EDrive\dev\luapack\src\utils\ZoneManager.lua
local ZONES = {
    { "Avispa Country Club",        -2667.810, -302.135,  -28.831,  -2646.400, -262.320,  71.169 },
    { "Easter Bay Airport",         -1315.420, -405.388,  15.406,   -1264.400, -209.543,  25.406 },
    { "Avispa Country Club",        -2550.040, -355.493,  0.000,    -2470.040, -318.493,  39.700 },
    { "Easter Bay Airport",         -1490.330, -209.543,  15.406,   -1264.400, -148.388,  25.406 },
    { "Garcia",                     -2395.140, -222.589,  -5.3,     -2354.090, -204.792,  200.000 },
    { "Shady Cabin",                -1632.830, -2263.440, -3.0,     -1601.330, -2231.790, 200.000 },
    { "East Los Santos",            2381.680,  -1494.030, -89.084,  2421.030,  -1454.350, 110.916 },
    { "LVA Freight Depot",          1236.630,  1163.410,  -89.084,  1277.050,  1203.280,  110.916 },
    { "Blackfield Intersection",    1277.050,  1044.690,  -89.084,  1315.350,  1087.630,  110.916 },
    { "Avispa Country Club",        -2470.040, -355.493,  0.000,    -2270.040, -318.493,  46.100 },
    { "Temple",                     1252.330,  -926.999,  -89.084,  1357.000,  -910.170,  110.916 },
    { "Unity Station",              1692.620,  -1971.800, -20.492,  1812.620,  -1932.800, 79.508 },
    { "LVA Freight Depot",          1315.350,  1044.690,  -89.084,  1375.600,  1087.630,  110.916 },
    { "Los Flores",                 2581.730,  -1454.350, -89.084,  2632.830,  -1393.420, 110.916 },
    { "Starfish Casino",            2437.390,  1858.100,  -39.084,  2495.090,  1970.850,  60.916 },
    { "Easter Bay Chemicals",       -1132.820, -787.391,  0.000,    -956.476,  -768.027,  200.000 },
    { "Downtown Los Santos",        1370.850,  -1170.870, -89.084,  1463.900,  -1130.850, 110.916 },
    { "Esplanade East",             -1620.300, 1176.520,  -4.5,     -1580.010, 1274.260,  200.000 },
    { "Market Station",             787.461,   -1410.930, -34.126,  866.009,   -1310.210, 65.874 },
    { "Linden Station",             2811.250,  1229.590,  -39.594,  2861.250,  1407.590,  60.406 },
    { "Montgomery Intersection",    1582.440,  347.457,   0.000,    1664.620,  401.750,   200.000 },
    { "Frederick Bridge",           2759.250,  296.501,   0.000,    2774.250,  594.757,   200.000 },
    { "Yellow Bell Station",        1377.480,  2600.430,  -21.926,  1492.450,  2687.360,  78.074 },
    { "Downtown Los Santos",        1507.510,  -1385.210, 110.916,  1582.550,  -1325.310, 335.916 },
    { "Jefferson",                  2185.330,  -1210.740, -89.084,  2281.450,  -1154.590, 110.916 },
    { "Mulholland",                 1318.130,  -910.170,  -89.084,  1357.000,  -768.027,  110.916 },
    { "Avispa Country Club",        -2361.510, -417.199,  0.000,    -2270.040, -355.493,  200.000 },
    { "Jefferson",                  1996.910,  -1449.670, -89.084,  2056.860,  -1350.720, 110.916 },
    { "Julius Thruway West",        1236.630,  2142.860,  -89.084,  1297.470,  2243.230,  110.916 },
    { "Jefferson",                  2124.660,  -1494.030, -89.084,  2266.210,  -1449.670, 110.916 },
    { "Julius Thruway North",       1848.400,  2478.490,  -89.084,  1938.800,  2553.490,  110.916 },
    { "Rodeo",                      422.680,   -1570.200, -89.084,  466.223,   -1406.050, 110.916 },
    { "Cranberry Station",          -2007.830, 56.306,    0.000,    -1922.000, 224.782,   100.000 },
    { "Downtown Los Santos",        1391.050,  -1026.330, -89.084,  1463.900,  -926.999,  110.916 },
    { "Redsands West",              1704.590,  2243.230,  -89.084,  1777.390,  2342.830,  110.916 },
    { "Little Mexico",              1758.900,  -1722.260, -89.084,  1812.620,  -1577.590, 110.916 },
    { "Blackfield Intersection",    1375.600,  823.228,   -89.084,  1457.390,  919.447,   110.916 },
    { "Los Santos International",   1974.630,  -2394.330, -39.084,  2089.000,  -2256.590, 60.916 },
    { "Beacon Hill",                -399.633,  -1075.520, -1.489,   -319.033,  -977.516,  198.511 },
    { "Rodeo",                      334.503,   -1501.950, -89.084,  422.680,   -1406.050, 110.916 },
    { "Richman",                    225.165,   -1369.620, -89.084,  334.503,   -1292.070, 110.916 },
    { "Downtown Los Santos",        1724.760,  -1250.900, -89.084,  1812.620,  -1150.870, 110.916 },
    { "The Strip",                  2027.400,  1703.230,  -89.084,  2137.400,  1783.230,  110.916 },
    { "Downtown Los Santos",        1378.330,  -1130.850, -89.084,  1463.900,  -1026.330, 110.916 },
    { "Blackfield Intersection",    1197.390,  1044.690,  -89.084,  1277.050,  1163.390,  110.916 },
    { "Conference Center",          1073.220,  -1842.270, -89.084,  1323.900,  -1804.210, 110.916 },
    { "Montgomery",                 1451.400,  347.457,   -6.1,     1582.440,  420.802,   200.000 },
    { "Foster Valley",              -2270.040, -430.276,  -1.2,     -2178.690, -324.114,  200.000 },
    { "Blackfield Chapel",          1325.600,  596.349,   -89.084,  1375.600,  795.010,   110.916 },
    { "Los Santos International",   2051.630,  -2597.260, -39.084,  2152.450,  -2394.330, 60.916 },
    { "Mulholland",                 1096.470,  -910.170,  -89.084,  1169.130,  -768.027,  110.916 },
    { "Yellow Bell Gol Course",     1457.460,  2723.230,  -89.084,  1534.560,  2863.230,  110.916 },
    { "The Strip",                  2027.400,  1783.230,  -89.084,  2162.390,  1863.230,  110.916 },
    { "Jefferson",                  2056.860,  -1210.740, -89.084,  2185.330,  -1126.320, 110.916 },
    { "Mulholland",                 952.604,   -937.184,  -89.084,  1096.470,  -860.619,  110.916 },
    { "Aldea Malvada",              -1372.140, 2498.520,  0.000,    -1277.590, 2615.350,  200.000 },
    { "Las Colinas",                2126.860,  -1126.320, -89.084,  2185.330,  -934.489,  110.916 },
    { "Las Colinas",                1994.330,  -1100.820, -89.084,  2056.860,  -920.815,  110.916 },
    { "Richman",                    647.557,   -954.662,  -89.084,  768.694,   -860.619,  110.916 },
    { "LVA Freight Depot",          1277.050,  1087.630,  -89.084,  1375.600,  1203.280,  110.916 },
    { "Julius Thruway North",       1377.390,  2433.230,  -89.084,  1534.560,  2507.230,  110.916 },
    { "Willowfield",                2201.820,  -2095.000, -89.084,  2324.000,  -1989.900, 110.916 },
    { "Julius Thruway North",       1704.590,  2342.830,  -89.084,  1848.400,  2433.230,  110.916 },
    { "Temple",                     1252.330,  -1130.850, -89.084,  1378.330,  -1026.330, 110.916 },
    { "Little Mexico",              1701.900,  -1842.270, -89.084,  1812.620,  -1722.260, 110.916 },
    { "Queens",                     -2411.220, 373.539,   0.000,    -2253.540, 458.411,   200.000 },
    { "Las Venturas Airport",       1515.810,  1586.400,  -12.500,  1729.950,  1714.560,  87.500 },
    { "Richman",                    225.165,   -1292.070, -89.084,  466.223,   -1235.070, 110.916 },
    { "Temple",                     1252.330,  -1026.330, -89.084,  1391.050,  -926.999,  110.916 },
    { "East Los Santos",            2266.260,  -1494.030, -89.084,  2381.680,  -1372.040, 110.916 },
    { "Julius Thruway East",        2623.180,  943.235,   -89.084,  2749.900,  1055.960,  110.916 },
    { "Willowfield",                2541.700,  -1941.400, -89.084,  2703.580,  -1852.870, 110.916 },
    { "Las Colinas",                2056.860,  -1126.320, -89.084,  2126.860,  -920.815,  110.916 },
    { "Julius Thruway East",        2625.160,  2202.760,  -89.084,  2685.160,  2442.550,  110.916 },
    { "Rodeo",                      225.165,   -1501.950, -89.084,  334.503,   -1369.620, 110.916 },
    { "Las Brujas",                 -365.167,  2123.010,  -3.0,     -208.570,  2217.680,  200.000 },
    { "Julius Thruway East",        2536.430,  2442.550,  -89.084,  2685.160,  2542.550,  110.916 },
    { "Rodeo",                      334.503,   -1406.050, -89.084,  466.223,   -1292.070, 110.916 },
    { "Vinewood",                   647.557,   -1227.280, -89.084,  787.461,   -1118.280, 110.916 },
    { "Rodeo",                      422.680,   -1684.650, -89.084,  558.099,   -1570.200, 110.916 },
    { "Julius Thruway North",       2498.210,  2542.550,  -89.084,  2685.160,  2626.550,  110.916 },
    { "Downtown Los Santos",        1724.760,  -1430.870, -89.084,  1812.620,  -1250.900, 110.916 },
    { "Rodeo",                      225.165,   -1684.650, -89.084,  312.803,   -1501.950, 110.916 },
    { "Jefferson",                  2056.860,  -1449.670, -89.084,  2266.210,  -1372.040, 110.916 },
    { "Hampton Barns",              603.035,   264.312,   0.000,    761.994,   366.572,   200.000 },
    { "Temple",                     1096.470,  -1130.840, -89.084,  1252.330,  -1026.330, 110.916 },
    { "Kincaid Bridge",             -1087.930, 855.370,   -89.084,  -961.950,  986.281,   110.916 },
    { "Verona Beach",               1046.150,  -1722.260, -89.084,  1161.520,  -1577.590, 110.916 },
    { "Commerce",                   1323.900,  -1722.260, -89.084,  1440.900,  -1577.590, 110.916 },
    { "Mulholland",                 1357.000,  -926.999,  -89.084,  1463.900,  -768.027,  110.916 },
    { "Rodeo",                      466.223,   -1570.200, -89.084,  558.099,   -1385.070, 110.916 },
    { "Mulholland",                 911.802,   -860.619,  -89.084,  1096.470,  -768.027,  110.916 },
    { "Mulholland",                 768.694,   -954.662,  -89.084,  952.604,   -860.619,  110.916 },
    { "Julius Thruway South",       2377.390,  788.894,   -89.084,  2537.390,  897.901,   110.916 },
    { "Idlewood",                   1812.620,  -1852.870, -89.084,  1971.660,  -1742.310, 110.916 },
    { "Ocean Docks",                2089.000,  -2394.330, -89.084,  2201.820,  -2235.840, 110.916 },
    { "Commerce",                   1370.850,  -1577.590, -89.084,  1463.900,  -1384.950, 110.916 },
    { "Julius Thruway North",       2121.400,  2508.230,  -89.084,  2237.400,  2663.170,  110.916 },
    { "Temple",                     1096.470,  -1026.330, -89.084,  1252.330,  -910.170,  110.916 },
    { "Glen Park",                  1812.620,  -1449.670, -89.084,  1996.910,  -1350.720, 110.916 },
    { "Easter Bay Airport",         -1242.980, -50.096,   0.000,    -1213.910, 578.396,   200.000 },
    { "Martin Bridge",              -222.179,  293.324,   0.000,    -122.126,  476.465,   200.000 },
    { "The Strip",                  2106.700,  1863.230,  -89.084,  2162.390,  2202.760,  110.916 },
    { "Willowfield",                2541.700,  -2059.230, -89.084,  2703.580,  -1941.400, 110.916 },
    { "Marina",                     807.922,   -1577.590, -89.084,  926.922,   -1416.250, 110.916 },
    { "Las Venturas Airport",       1457.370,  1143.210,  -89.084,  1777.400,  1203.280,  110.916 },
    { "Idlewood",                   1812.620,  -1742.310, -89.084,  1951.660,  -1602.310, 110.916 },
    { "Esplanade East",             -1580.010, 1025.980,  -6.1,     -1499.890, 1274.260,  200.000 },
    { "Downtown Los Santos",        1370.850,  -1384.950, -89.084,  1463.900,  -1170.870, 110.916 },
    { "The Mako Span",              1664.620,  401.750,   0.000,    1785.140,  567.203,   200.000 },
    { "Rodeo",                      312.803,   -1684.650, -89.084,  422.680,   -1501.950, 110.916 },
    { "Pershing Square",            1440.900,  -1722.260, -89.084,  1583.500,  -1577.590, 110.916 },
    { "Mulholland",                 687.802,   -860.619,  -89.084,  911.802,   -768.027,  110.916 },
    { "Gant Bridge",                -2741.070, 1490.470,  -6.1,     -2616.400, 1659.680,  200.000 },
    { "Las Colinas",                2185.330,  -1154.590, -89.084,  2281.450,  -934.489,  110.916 },
    { "Mulholland",                 1169.130,  -910.170,  -89.084,  1318.130,  -768.027,  110.916 },
    { "Julius Thruway North",       1938.800,  2508.230,  -89.084,  2121.400,  2624.230,  110.916 },
    { "Commerce",                   1667.960,  -1577.590, -89.084,  1812.620,  -1430.870, 110.916 },
    { "Rodeo",                      72.648,    -1544.170, -89.084,  225.165,   -1404.970, 110.916 },
    { "Roca Escalante",             2536.430,  2202.760,  -89.084,  2625.160,  2442.550,  110.916 },
    { "Rodeo",                      72.648,    -1684.650, -89.084,  225.165,   -1544.170, 110.916 },
    { "Market",                     952.663,   -1310.210, -89.084,  1072.660,  -1130.850, 110.916 },
    { "Las Colinas",                2632.740,  -1135.040, -89.084,  2747.740,  -945.035,  110.916 },
    { "Mulholland",                 861.085,   -674.885,  -89.084,  1156.550,  -600.896,  110.916 },
    { "King's",                     -2253.540, 373.539,   -9.1,     -1993.280, 458.411,   200.000 },
    { "Redsands East",              1848.400,  2342.830,  -89.084,  2011.940,  2478.490,  110.916 },
    { "Downtown",                   -1580.010, 744.267,   -6.1,     -1499.890, 1025.980,  200.000 },
    { "Conference Center",          1046.150,  -1804.210, -89.084,  1323.900,  -1722.260, 110.916 },
    { "Richman",                    647.557,   -1118.280, -89.084,  787.461,   -954.662,  110.916 },
    { "Ocean Flats",                -2994.490, 277.411,   -9.1,     -2867.850, 458.411,   200.000 },
    { "Greenglass College",         964.391,   930.890,   -89.084,  1166.530,  1044.690,  110.916 },
    { "Glen Park",                  1812.620,  -1100.820, -89.084,  1994.330,  -973.380,  110.916 },
    { "LVA Freight Depot",          1375.600,  919.447,   -89.084,  1457.370,  1203.280,  110.916 },
    { "Regular Tom",                -405.770,  1712.860,  -3.0,     -276.719,  1892.750,  200.000 },
    { "Verona Beach",               1161.520,  -1722.260, -89.084,  1323.900,  -1577.590, 110.916 },
    { "East Los Santos",            2281.450,  -1372.040, -89.084,  2381.680,  -1135.040, 110.916 },
    { "Caligula's Palace",          2137.400,  1703.230,  -89.084,  2437.390,  1783.230,  110.916 },
    { "Idlewood",                   1951.660,  -1742.310, -89.084,  2124.660,  -1602.310, 110.916 },
    { "Pilgrim",                    2624.400,  1383.230,  -89.084,  2685.160,  1783.230,  110.916 },
    { "Idlewood",                   2124.660,  -1742.310, -89.084,  2222.560,  -1494.030, 110.916 },
    { "Queens",                     -2533.040, 458.411,   0.000,    -2329.310, 578.396,   200.000 },
    { "Downtown",                   -1871.720, 1176.420,  -4.5,     -1620.300, 1274.260,  200.000 },
    { "Commerce",                   1583.500,  -1722.260, -89.084,  1758.900,  -1577.590, 110.916 },
    { "East Los Santos",            2381.680,  -1454.350, -89.084,  2462.130,  -1135.040, 110.916 },
    { "Marina",                     647.712,   -1577.590, -89.084,  807.922,   -1416.250, 110.916 },
    { "Richman",                    72.648,    -1404.970, -89.084,  225.165,   -1235.070, 110.916 },
    { "Vinewood",                   647.712,   -1416.250, -89.084,  787.461,   -1227.280, 110.916 },
    { "East Los Santos",            2222.560,  -1628.530, -89.084,  2421.030,  -1494.030, 110.916 },
    { "Rodeo",                      558.099,   -1684.650, -89.084,  647.522,   -1384.930, 110.916 },
    { "Easter Tunnel",              -1709.710, -833.034,  -1.5,     -1446.010, -730.118,  200.000 },
    { "Rodeo",                      466.223,   -1385.070, -89.084,  647.522,   -1235.070, 110.916 },
    { "Redsands East",              1817.390,  2202.760,  -89.084,  2011.940,  2342.830,  110.916 },
    { "The Clown's Pocket",         2162.390,  1783.230,  -89.084,  2437.390,  1883.230,  110.916 },
    { "Idlewood",                   1971.660,  -1852.870, -89.084,  2222.560,  -1742.310, 110.916 },
    { "Montgomery Intersection",    1546.650,  208.164,   0.000,    1745.830,  347.457,   200.000 },
    { "Willowfield",                2089.000,  -2235.840, -89.084,  2201.820,  -1989.900, 110.916 },
    { "Temple",                     952.663,   -1130.840, -89.084,  1096.470,  -937.184,  110.916 },
    { "Prickle Pine",               1848.400,  2553.490,  -89.084,  1938.800,  2863.230,  110.916 },
    { "Los Santos International",   1400.970,  -2669.260, -39.084,  2189.820,  -2597.260, 60.916 },
    { "Garver Bridge",              -1213.910, 950.022,   -89.084,  -1087.930, 1178.930,  110.916 },
    { "Garver Bridge",              -1339.890, 828.129,   -89.084,  -1213.910, 1057.040,  110.916 },
    { "Kincaid Bridge",             -1339.890, 599.218,   -89.084,  -1213.910, 828.129,   110.916 },
    { "Kincaid Bridge",             -1213.910, 721.111,   -89.084,  -1087.930, 950.022,   110.916 },
    { "Verona Beach",               930.221,   -2006.780, -89.084,  1073.220,  -1804.210, 110.916 },
    { "Verdant Bluffs",             1073.220,  -2006.780, -89.084,  1249.620,  -1842.270, 110.916 },
    { "Vinewood",                   787.461,   -1130.840, -89.084,  952.604,   -954.662,  110.916 },
    { "Vinewood",                   787.461,   -1310.210, -89.084,  952.663,   -1130.840, 110.916 },
    { "Commerce",                   1463.900,  -1577.590, -89.084,  1667.960,  -1430.870, 110.916 },
    { "Market",                     787.461,   -1416.250, -89.084,  1072.660,  -1310.210, 110.916 },
    { "Rockshore West",             2377.390,  596.349,   -89.084,  2537.390,  788.894,   110.916 },
    { "Julius Thruway North",       2237.400,  2542.550,  -89.084,  2498.210,  2663.170,  110.916 },
    { "East Beach",                 2632.830,  -1668.130, -89.084,  2747.740,  -1393.420, 110.916 },
    { "Fallow Bridge",              434.341,   366.572,   0.000,    603.035,   555.680,   200.000 },
    { "Willowfield",                2089.000,  -1989.900, -89.084,  2324.000,  -1852.870, 110.916 },
    { "Chinatown",                  -2274.170, 578.396,   -7.6,     -2078.670, 744.170,   200.000 },
    { "El Castillo del Diablo",     -208.570,  2337.180,  0.000,    8.430,     2487.180,  200.000 },
    { "Ocean Docks",                2324.000,  -2145.100, -89.084,  2703.580,  -2059.230, 110.916 },
    { "Easter Bay Chemicals",       -1132.820, -768.027,  0.000,    -956.476,  -578.118,  200.000 },
    { "The Visage",                 1817.390,  1703.230,  -89.084,  2027.400,  1863.230,  110.916 },
    { "Ocean Flats",                -2994.490, -430.276,  -1.2,     -2831.890, -222.589,  200.000 },
    { "Richman",                    321.356,   -860.619,  -89.084,  687.802,   -768.027,  110.916 },
    { "Green Palms",                176.581,   1305.450,  -3.0,     338.658,   1520.720,  200.000 },
    { "Richman",                    321.356,   -768.027,  -89.084,  700.794,   -674.885,  110.916 },
    { "Starfish Casino",            2162.390,  1883.230,  -89.084,  2437.390,  2012.180,  110.916 },
    { "East Beach",                 2747.740,  -1668.130, -89.084,  2959.350,  -1498.620, 110.916 },
    { "Jefferson",                  2056.860,  -1372.040, -89.084,  2281.450,  -1210.740, 110.916 },
    { "Downtown Los Santos",        1463.900,  -1290.870, -89.084,  1724.760,  -1150.870, 110.916 },
    { "Downtown Los Santos",        1463.900,  -1430.870, -89.084,  1724.760,  -1290.870, 110.916 },
    { "Garver Bridge",              -1499.890, 696.442,   -179.615, -1339.890, 925.353,   20.385 },
    { "Julius Thruway South",       1457.390,  823.228,   -89.084,  2377.390,  863.229,   110.916 },
    { "East Los Santos",            2421.030,  -1628.530, -89.084,  2632.830,  -1454.350, 110.916 },
    { "Greenglass College",         964.391,   1044.690,  -89.084,  1197.390,  1203.220,  110.916 },
    { "Las Colinas",                2747.740,  -1120.040, -89.084,  2959.350,  -945.035,  110.916 },
    { "Mulholland",                 737.573,   -768.027,  -89.084,  1142.290,  -674.885,  110.916 },
    { "Ocean Docks",                2201.820,  -2730.880, -89.084,  2324.000,  -2418.330, 110.916 },
    { "East Los Santos",            2462.130,  -1454.350, -89.084,  2581.730,  -1135.040, 110.916 },
    { "Ganton",                     2222.560,  -1722.330, -89.084,  2632.830,  -1628.530, 110.916 },
    { "Avispa Country Club",        -2831.890, -430.276,  -6.1,     -2646.400, -222.589,  200.000 },
    { "Willowfield",                1970.620,  -2179.250, -89.084,  2089.000,  -1852.870, 110.916 },
    { "Esplanade North",            -1982.320, 1274.260,  -4.5,     -1524.240, 1358.900,  200.000 },
    { "The High Roller",            1817.390,  1283.230,  -89.084,  2027.390,  1469.230,  110.916 },
    { "Ocean Docks",                2201.820,  -2418.330, -89.084,  2324.000,  -2095.000, 110.916 },
    { "Last Dime Motel",            1823.080,  596.349,   -89.084,  1997.220,  823.228,   110.916 },
    { "Bayside Marina",             -2353.170, 2275.790,  0.000,    -2153.170, 2475.790,  200.000 },
    { "King's",                     -2329.310, 458.411,   -7.6,     -1993.280, 578.396,   200.000 },
    { "El Corona",                  1692.620,  -2179.250, -89.084,  1812.620,  -1842.270, 110.916 },
    { "Blackfield Chapel",          1375.600,  596.349,   -89.084,  1558.090,  823.228,   110.916 },
    { "The Pink Swan",              1817.390,  1083.230,  -89.084,  2027.390,  1283.230,  110.916 },
    { "Julius Thruway West",        1197.390,  1163.390,  -89.084,  1236.630,  2243.230,  110.916 },
    { "Los Flores",                 2581.730,  -1393.420, -89.084,  2747.740,  -1135.040, 110.916 },
    { "The Visage",                 1817.390,  1863.230,  -89.084,  2106.700,  2011.830,  110.916 },
    { "Prickle Pine",               1938.800,  2624.230,  -89.084,  2121.400,  2861.550,  110.916 },
    { "Verona Beach",               851.449,   -1804.210, -89.084,  1046.150,  -1577.590, 110.916 },
    { "Robada Intersection",        -1119.010, 1178.930,  -89.084,  -862.025,  1351.450,  110.916 },
    { "Linden Side",                2749.900,  943.235,   -89.084,  2923.390,  1198.990,  110.916 },
    { "Ocean Docks",                2703.580,  -2302.330, -89.084,  2959.350,  -2126.900, 110.916 },
    { "Willowfield",                2324.000,  -2059.230, -89.084,  2541.700,  -1852.870, 110.916 },
    { "King's",                     -2411.220, 265.243,   -9.1,     -1993.280, 373.539,   200.000 },
    { "Commerce",                   1323.900,  -1842.270, -89.084,  1701.900,  -1722.260, 110.916 },
    { "Mulholland",                 1269.130,  -768.027,  -89.084,  1414.070,  -452.425,  110.916 },
    { "Marina",                     647.712,   -1804.210, -89.084,  851.449,   -1577.590, 110.916 },
    { "Battery Point",              -2741.070, 1268.410,  -4.5,     -2533.040, 1490.470,  200.000 },
    { "The Four Dragons Casino",    1817.390,  863.232,   -89.084,  2027.390,  1083.230,  110.916 },
    { "Blackfield",                 964.391,   1203.220,  -89.084,  1197.390,  1403.220,  110.916 },
    { "Julius Thruway North",       1534.560,  2433.230,  -89.084,  1848.400,  2583.230,  110.916 },
    { "Yellow Bell Gol Course",     1117.400,  2723.230,  -89.084,  1457.460,  2863.230,  110.916 },
    { "Idlewood",                   1812.620,  -1602.310, -89.084,  2124.660,  -1449.670, 110.916 },
    { "Redsands West",              1297.470,  2142.860,  -89.084,  1777.390,  2243.230,  110.916 },
    { "Doherty",                    -2270.040, -324.114,  -1.2,     -1794.920, -222.589,  200.000 },
    { "Hilltop Farm",               967.383,   -450.390,  -3.0,     1176.780,  -217.900,  200.000 },
    { "Las Barrancas",              -926.130,  1398.730,  -3.0,     -719.234,  1634.690,  200.000 },
    { "Pirates in Men's Pants",     1817.390,  1469.230,  -89.084,  2027.400,  1703.230,  110.916 },
    { "City Hall",                  -2867.850, 277.411,   -9.1,     -2593.440, 458.411,   200.000 },
    { "Avispa Country Club",        -2646.400, -355.493,  0.000,    -2270.040, -222.589,  200.000 },
    { "The Strip",                  2027.400,  863.229,   -89.084,  2087.390,  1703.230,  110.916 },
    { "Hashbury",                   -2593.440, -222.589,  -1.0,     -2411.220, 54.722,    200.000 },
    { "Los Santos International",   1852.000,  -2394.330, -89.084,  2089.000,  -2179.250, 110.916 },
    { "Whitewood Estates",          1098.310,  1726.220,  -89.084,  1197.390,  2243.230,  110.916 },
    { "Sherman Reservoir",          -789.737,  1659.680,  -89.084,  -599.505,  1929.410,  110.916 },
    { "El Corona",                  1812.620,  -2179.250, -89.084,  1970.620,  -1852.870, 110.916 },
    { "Downtown",                   -1700.010, 744.267,   -6.1,     -1580.010, 1176.520,  200.000 },
    { "Foster Valley",              -2178.690, -1250.970, 0.000,    -1794.920, -1115.580, 200.000 },
    { "Las Payasadas",              -354.332,  2580.360,  2.0,      -133.625,  2816.820,  200.000 },
    { "Valle Ocultado",             -936.668,  2611.440,  2.0,      -715.961,  2847.900,  200.000 },
    { "Blackfield Intersection",    1166.530,  795.010,   -89.084,  1375.600,  1044.690,  110.916 },
    { "Ganton",                     2222.560,  -1852.870, -89.084,  2632.830,  -1722.330, 110.916 },
    { "Easter Bay Airport",         -1213.910, -730.118,  0.000,    -1132.820, -50.096,   200.000 },
    { "Redsands East",              1817.390,  2011.830,  -89.084,  2106.700,  2202.760,  110.916 },
    { "Esplanade East",             -1499.890, 578.396,   -79.615,  -1339.890, 1274.260,  20.385 },
    { "Caligula's Palace",          2087.390,  1543.230,  -89.084,  2437.390,  1703.230,  110.916 },
    { "Royal Casino",               2087.390,  1383.230,  -89.084,  2437.390,  1543.230,  110.916 },
    { "Richman",                    72.648,    -1235.070, -89.084,  321.356,   -1008.150, 110.916 },
    { "Starfish Casino",            2437.390,  1783.230,  -89.084,  2685.160,  2012.180,  110.916 },
    { "Mulholland",                 1281.130,  -452.425,  -89.084,  1641.130,  -290.913,  110.916 },
    { "Downtown",                   -1982.320, 744.170,   -6.1,     -1871.720, 1274.260,  200.000 },
    { "Hankypanky Point",           2576.920,  62.158,    0.000,    2759.250,  385.503,   200.000 },
    { "K.A.C.C. Military Fuels",    2498.210,  2626.550,  -89.084,  2749.900,  2861.550,  110.916 },
    { "Harry Gold Parkway",         1777.390,  863.232,   -89.084,  1817.390,  2342.830,  110.916 },
    { "Bayside Tunnel",             -2290.190, 2548.290,  -89.084,  -1950.190, 2723.290,  110.916 },
    { "Ocean Docks",                2324.000,  -2302.330, -89.084,  2703.580,  -2145.100, 110.916 },
    { "Richman",                    321.356,   -1044.070, -89.084,  647.557,   -860.619,  110.916 },
    { "Randolph Industrial Estate", 1558.090,  596.349,   -89.084,  1823.080,  823.235,   110.916 },
    { "East Beach",                 2632.830,  -1852.870, -89.084,  2959.350,  -1668.130, 110.916 },
    { "Flint Water",                -314.426,  -753.874,  -89.084,  -106.339,  -463.073,  110.916 },
    { "Blueberry",                  19.607,    -404.136,  3.8,      349.607,   -220.137,  200.000 },
    { "Linden Station",             2749.900,  1198.990,  -89.084,  2923.390,  1548.990,  110.916 },
    { "Glen Park",                  1812.620,  -1350.720, -89.084,  2056.860,  -1100.820, 110.916 },
    { "Downtown",                   -1993.280, 265.243,   -9.1,     -1794.920, 578.396,   200.000 },
    { "Redsands West",              1377.390,  2243.230,  -89.084,  1704.590,  2433.230,  110.916 },
    { "Richman",                    321.356,   -1235.070, -89.084,  647.522,   -1044.070, 110.916 },
    { "Gant Bridge",                -2741.450, 1659.680,  -6.1,     -2616.400, 2175.150,  200.000 },
    { "Lil' Probe Inn",             -90.218,   1286.850,  -3.0,     153.859,   1554.120,  200.000 },
    { "Flint Intersection",         -187.700,  -1596.760, -89.084,  17.063,    -1276.600, 110.916 },
    { "Las Colinas",                2281.450,  -1135.040, -89.084,  2632.740,  -945.035,  110.916 },
    { "Sobell Rail Yards",          2749.900,  1548.990,  -89.084,  2923.390,  1937.250,  110.916 },
    { "The Emerald Isle",           2011.940,  2202.760,  -89.084,  2237.400,  2508.230,  110.916 },
    { "El Castillo del Diablo",     -208.570,  2123.010,  -7.6,     114.033,   2337.180,  200.000 },
    { "Santa Flora",                -2741.070, 458.411,   -7.6,     -2533.040, 793.411,   200.000 },
    { "Playa del Seville",          2703.580,  -2126.900, -89.084,  2959.350,  -1852.870, 110.916 },
    { "Market",                     926.922,   -1577.590, -89.084,  1370.850,  -1416.250, 110.916 },
    { "Queens",                     -2593.440, 54.722,    0.000,    -2411.220, 458.411,   200.000 },
    { "Pilson Intersection",        1098.390,  2243.230,  -89.084,  1377.390,  2507.230,  110.916 },
    { "Spinybed",                   2121.400,  2663.170,  -89.084,  2498.210,  2861.550,  110.916 },
    { "Pilgrim",                    2437.390,  1383.230,  -89.084,  2624.400,  1783.230,  110.916 },
    { "Blackfield",                 964.391,   1403.220,  -89.084,  1197.390,  1726.220,  110.916 },
    { "'The Big Ear'",              -410.020,  1403.340,  -3.0,     -137.969,  1681.230,  200.000 },
    { "Dillimore",                  580.794,   -674.885,  -9.5,     861.085,   -404.790,  200.000 },
    { "El Quebrados",               -1645.230, 2498.520,  0.000,    -1372.140, 2777.850,  200.000 },
    { "Esplanade North",            -2533.040, 1358.900,  -4.5,     -1996.660, 1501.210,  200.000 },
    { "Easter Bay Airport",         -1499.890, -50.096,   -1.0,     -1242.980, 249.904,   200.000 },
    { "Fisher's Lagoon",            1916.990,  -233.323,  -100.000, 2131.720,  13.800,    200.000 },
    { "Mulholland",                 1414.070,  -768.027,  -89.084,  1667.610,  -452.425,  110.916 },
    { "East Beach",                 2747.740,  -1498.620, -89.084,  2959.350,  -1120.040, 110.916 },
    { "San Andreas Sound",          2450.390,  385.503,   -100.000, 2759.250,  562.349,   200.000 },
    { "Shady Creeks",               -2030.120, -2174.890, -6.1,     -1820.640, -1771.660, 200.000 },
    { "Market",                     1072.660,  -1416.250, -89.084,  1370.850,  -1130.850, 110.916 },
    { "Rockshore West",             1997.220,  596.349,   -89.084,  2377.390,  823.228,   110.916 },
    { "Prickle Pine",               1534.560,  2583.230,  -89.084,  1848.400,  2863.230,  110.916 },
    { "Easter Basin",               -1794.920, -50.096,   -1.04,    -1499.890, 249.904,   200.000 },
    { "Leafy Hollow",               -1166.970, -1856.030, 0.000,    -815.624,  -1602.070, 200.000 },
    { "LVA Freight Depot",          1457.390,  863.229,   -89.084,  1777.400,  1143.210,  110.916 },
    { "Prickle Pine",               1117.400,  2507.230,  -89.084,  1534.560,  2723.230,  110.916 },
    { "Blueberry",                  104.534,   -220.137,  2.3,      349.607,   152.236,   200.000 },
    { "El Castillo del Diablo",     -464.515,  2217.680,  0.000,    -208.570,  2580.360,  200.000 },
    { "Downtown",                   -2078.670, 578.396,   -7.6,     -1499.890, 744.267,   200.000 },
    { "Rockshore East",             2537.390,  676.549,   -89.084,  2902.350,  943.235,   110.916 },
    { "San Fierro Bay",             -2616.400, 1501.210,  -3.0,     -1996.660, 1659.680,  200.000 },
    { "Paradiso",                   -2741.070, 793.411,   -6.1,     -2533.040, 1268.410,  200.000 },
    { "The Camel's Toe",            2087.390,  1203.230,  -89.084,  2640.400,  1383.230,  110.916 },
    { "Old Venturas Strip",         2162.390,  2012.180,  -89.084,  2685.160,  2202.760,  110.916 },
    { "Juniper Hill",               -2533.040, 578.396,   -7.6,     -2274.170, 968.369,   200.000 },
    { "Juniper Hollow",             -2533.040, 968.369,   -6.1,     -2274.170, 1358.900,  200.000 },
    { "Roca Escalante",             2237.400,  2202.760,  -89.084,  2536.430,  2542.550,  110.916 },
    { "Julius Thruway East",        2685.160,  1055.960,  -89.084,  2749.900,  2626.550,  110.916 },
    { "Verona Beach",               647.712,   -2173.290, -89.084,  930.221,   -1804.210, 110.916 },
    { "Foster Valley",              -2178.690, -599.884,  -1.2,     -1794.920, -324.114,  200.000 },
    { "Arco del Oeste",             -901.129,  2221.860,  0.000,    -592.090,  2571.970,  200.000 },
    { "Fallen Tree",                -792.254,  -698.555,  -5.3,     -452.404,  -380.043,  200.000 },
    { "The Farm",                   -1209.670, -1317.100, 114.981,  -908.161,  -787.391,  251.981 },
    { "The Sherman Dam",            -968.772,  1929.410,  -3.0,     -481.126,  2155.260,  200.000 },
    { "Esplanade North",            -1996.660, 1358.900,  -4.5,     -1524.240, 1592.510,  200.000 },
    { "Financial",                  -1871.720, 744.170,   -6.1,     -1701.300, 1176.420,  300.000 },
    { "Garcia",                     -2411.220, -222.589,  -1.14,    -2173.040, 265.243,   200.000 },
    { "Montgomery",                 1119.510,  119.526,   -3.0,     1451.400,  493.323,   200.000 },
    { "Creek",                      2749.900,  1937.250,  -89.084,  2921.620,  2669.790,  110.916 },
    { "Los Santos International",   1249.620,  -2394.330, -89.084,  1852.000,  -2179.250, 110.916 },
    { "Santa Maria Beach",          72.648,    -2173.290, -89.084,  342.648,   -1684.650, 110.916 },
    { "Mulholland Intersection",    1463.900,  -1150.870, -89.084,  1812.620,  -768.027,  110.916 },
    { "Angel Pine",                 -2324.940, -2584.290, -6.1,     -1964.220, -2212.110, 200.000 },
    { "Verdant Meadows",            37.032,    2337.180,  -3.0,     435.988,   2677.900,  200.000 },
    { "Octane Springs",             338.658,   1228.510,  0.000,    664.308,   1655.050,  200.000 },
    { "Come-A-Lot",                 2087.390,  943.235,   -89.084,  2623.180,  1203.230,  110.916 },
    { "Redsands West",              1236.630,  1883.110,  -89.084,  1777.390,  2142.860,  110.916 },
    { "Santa Maria Beach",          342.648,   -2173.290, -89.084,  647.712,   -1684.650, 110.916 },
    { "Verdant Bluffs",             1249.620,  -2179.250, -89.084,  1692.620,  -1842.270, 110.916 },
    { "Las Venturas Airport",       1236.630,  1203.280,  -89.084,  1457.370,  1883.110,  110.916 },
    { "Flint Range",                -594.191,  -1648.550, 0.000,    -187.700,  -1276.600, 200.000 },
    { "Verdant Bluffs",             930.221,   -2488.420, -89.084,  1249.620,  -2006.780, 110.916 },
    { "Palomino Creek",             2160.220,  -149.004,  0.000,    2576.920,  228.322,   200.000 },
    { "Ocean Docks",                2373.770,  -2697.090, -89.084,  2809.220,  -2330.460, 110.916 },
    { "Easter Bay Airport",         -1213.910, -50.096,   -4.5,     -947.980,  578.396,   200.000 },
    { "Whitewood Estates",          883.308,   1726.220,  -89.084,  1098.310,  2507.230,  110.916 },
    { "Calton Heights",             -2274.170, 744.170,   -6.1,     -1982.320, 1358.900,  200.000 },
    { "Easter Basin",               -1794.920, 249.904,   -9.1,     -1242.980, 578.396,   200.000 },
    { "Los Santos Inlet",           -321.744,  -2224.430, -89.084,  44.615,    -1724.430, 110.916 },
    { "Doherty",                    -2173.040, -222.589,  -1.0,     -1794.920, 265.243,   200.000 },
    { "Mount Chiliad",              -2178.690, -2189.910, -47.917,  -2030.120, -1771.660, 576.083 },
    { "Fort Carson",                -376.233,  826.326,   -3.0,     123.717,   1220.440,  200.000 },
    { "Foster Valley",              -2178.690, -1115.580, 0.000,    -1794.920, -599.884,  200.000 },
    { "Ocean Flats",                -2994.490, -222.589,  -1.0,     -2593.440, 277.411,   200.000 },
    { "Fern Ridge",                 508.189,   -139.259,  0.000,    1306.660,  119.526,   200.000 },
    { "Bayside",                    -2741.070, 2175.150,  0.000,    -2353.170, 2722.790,  200.000 },
    { "Las Venturas Airport",       1457.370,  1203.280,  -89.084,  1777.390,  1883.110,  110.916 },
    { "Blueberry Acres",            -319.676,  -220.137,  0.000,    104.534,   293.324,   200.000 },
    { "Palisades",                  -2994.490, 458.411,   -6.1,     -2741.070, 1339.610,  200.000 },
    { "North Rock",                 2285.370,  -768.027,  0.000,    2770.590,  -269.740,  200.000 },
    { "Hunter Quarry",              337.244,   710.840,   -115.239, 860.554,   1031.710,  203.761 },
    { "Los Santos International",   1382.730,  -2730.880, -89.084,  2201.820,  -2394.330, 110.916 },
    { "Missionary Hill",            -2994.490, -811.276,  0.000,    -2178.690, -430.276,  200.000 },
    { "San Fierro Bay",             -2616.400, 1659.680,  -3.0,     -1996.660, 2175.150,  200.000 },
    { "Restricted Area",            -91.586,   1655.050,  -50.000,  421.234,   2123.010,  250.000 },
    { "Mount Chiliad",              -2997.470, -1115.580, -47.917,  -2178.690, -971.913,  576.083 },
    { "Mount Chiliad",              -2178.690, -1771.660, -47.917,  -1936.120, -1250.970, 576.083 },
    { "Easter Bay Airport",         -1794.920, -730.118,  -3.0,     -1213.910, -50.096,   200.000 },
    { "The Panopticon",             -947.980,  -304.320,  -1.1,     -319.676,  327.071,   200.000 },
    { "Shady Creeks",               -1820.640, -2643.680, -8.0,     -1226.780, -1771.660, 200.000 },
    { "Back o Beyond",              -1166.970, -2641.190, 0.000,    -321.744,  -1856.030, 200.000 },
    { "Mount Chiliad",              -2994.490, -2189.910, -47.917,  -2178.690, -1115.580, 576.083 },
    { "Tierra Robada",              -1213.910, 596.349,   -242.990, -480.539,  1659.680,  900.000 },
    { "Flint County",               -1213.910, -2892.970, -242.990, 44.615,    -768.027,  900.000 },
    { "Whetstone",                  -2997.470, -2892.970, -242.990, -1213.910, -1115.580, 900.000 },
    { "Bone County",                -480.539,  596.349,   -242.990, 869.461,   2993.870,  900.000 },
    { "Tierra Robada",              -2997.470, 1659.680,  -242.990, -480.539,  2993.870,  900.000 },
    { "San Fierro",                 -2997.470, -1115.580, -242.990, -1213.910, 1659.680,  900.000 },
    { "Las Venturas",               869.461,   596.349,   -242.990, 2997.060,  2993.870,  900.000 },
    { "Red County",                 -1213.910, -768.027,  -242.990, 2997.060,  596.349,   900.000 },
    { "Los Santos",                 44.615,    -2892.970, -242.990, 2997.060,  -768.027,  900.000 }
}

local ZoneManager = {}

function ZoneManager:get_zone(x, y)
    for _, zone in ipairs(ZONES) do
        if x >= zone[2] and y >= zone[3] and x <= zone[5] and y <= zone[6] then
            return zone[1]
        end
    end
    return "Unknown"
end

function ZoneManager:get_current_zone()
    if getActiveInterior() ~= 0 then
        return "Interior"
    end

    local px, py, pz = getCharCoordinates(PLAYER_PED)
    return self:get_zone(px, py)
end

return ZoneManager

end

local package_check = require('src.core.Package')
package_check.count=310
package_check.note="Turf and point timers now refresh after captures and paychecks."
local ready, mismatch = package_check.check({
    ["lib/dkjson.lua"] = "1f56a6971ffce3021ece3afdc06163f10bee91264d0d29cc88bbbeb43cffd2d2",
    ["lib/effil.lua"] = "5685236a73337237372226bef9740a6f7cb981998912724a0e4bd326da7e96dd",
    ["lib/fAwesome7.lua"] = "17a682f6d4c8b9dcf4bcd94c94610ac5cda1bc0bbdf6513386791f72ca73448a",
    ["lib/game/keys.lua"] = "10bfe26a67586eabf07823077ab5ba6acd78ebda7666179eaea91fcf2a6a5836",
    ["lib/leone/upmimgui/cdefs.lua"] = "0779013e8586605c2daa3270b77d616af08e5fc109d02f80aa9011d846e41ee7",
    ["lib/leone/upmimgui/cimguidx9.dll"] = "8e00117fca5dc8f7b8e2f90996533f65ddcc3435671e0bb1e6502b9319345141",
    ["lib/leone/upmimgui/dx9.lua"] = "dec6a73133cdeb210be7c7937b445f3e0393a74337f24a39b7e0cd5b2250781a",
    ["lib/leone/upmimgui/imgui.lua"] = "038fb246a49ded24e13c45910c908c014eb1bfe9c5b145f56c2689b8694d8a0f",
    ["lib/leone/upmimgui/init.lua"] = "774f9d45dbb496351b10b7177b69126fcf7d20036260f8c1764de188619e14e1",
    ["lib/leone/upmimgui/win32.lua"] = "697a7c1e22c9bea1849cfd926e0e0c72d61a82ed5f3ac0450559cae17bb1d4f6",
    ["lib/libeffil.dll"] = "8ac736f5d9116fda2682909477bb7da83e53fbc1eaaeb2826aec35dbd6da874c",
    ["lib/samp/events/bitstream_io.lua"] = "7f62d7dffa26d0f723a1a307eb04b022fcafb79959e1ed4fa3c348a52bcb1ec9",
    ["lib/samp/events/core.lua"] = "54a16caa6c9d073031d2c3706c34e4f83f7736b202a7efc804fd50708c6c2f75",
    ["lib/samp/events/extra_types.lua"] = "89cf1988d8fd450f67ad4778aecc63e36ec353419cb8e31342ee7083e7cc4783",
    ["lib/samp/events/handlers.lua"] = "1d6d2498fa90cf692809f6cd4ba3e3d30615c3b8f7764bfdfbe863ee244a81c8",
    ["lib/samp/events/utils.lua"] = "0585c8ee8d65ac0b389c320baa9d0c7a17393640b1e13ddd3cc1ff0ec93e381f",
    ["lib/samp/events.lua"] = "af575f181035ffec76424b3feb2554662e81289c85e9a305637aba9445b7d440",
    ["lib/samp/raknet.lua"] = "d0c47eefefe87387d00e806274d69a0dd2a22e885aa934fe08ec82b89cd1a3a1",
    ["lib/samp/synchronization.lua"] = "1609e479684198d343cac5c8f4f5a521ba631eb80f7231ef4a103c3315d9b6fc",
    ["lib/sampfuncs.lua"] = "7c2528ec287d4ffdcb381f3a96a6678361075828cc727e9ff2e9cb91d4ad0cd3",
    ["lib/vector3d.lua"] = "53ef9eedad5994e05320dcb5c14b504dd6c09e6a70111d76eb60a52d6c4a68af",
    ["lib/vkeys.lua"] = "a74b3f76666e8c8b9fa078e239bcfd3123762ee064c242f9349fdda9a449718b",
    ["lib/windows/message.lua"] = "4ab3845c28e7755c86736162fd22cba165e534ec1df5c76665ce8ffdbb8a929f",
    ["resource/Leone Menu/leone-logo.png"] = "0f96d0383ff4f44e79f204e013143323f5fdfc69e1e8f3fe2f237d4dd7c8ceaf",
    ["resource/Leone Menu/modloadedin.mp3"] = "cd84743053dbe226d1bd6b628c89e41e7842b8bca98d70c4aba8743e759cd6a2",
    ["resource/Leone Menu/skin-overrides/1.png"] = "6ee1cbe21ca7cf586817fb9d6af104d630ea6fcc8e5884d35a8a4c33cfaa49e0",
    ["resource/Leone Menu/skin-overrides/2.png"] = "d6aaf2264385181b7c446b06d0ed60d420d3a7fc31cdefb406186c6e14daf9b0",
    ["resource/Leone Menu/skins/0.png"] = "e17e549042588dd0e2e48f751e51659afde26a3ac4afb163e583c860f39830ec",
    ["resource/Leone Menu/skins/1.png"] = "0d0cfe877bde41cf5a3a6dc61b2a45cf6b8497995380006951c372b520be9bd1",
    ["resource/Leone Menu/skins/10.png"] = "03daf473defd5c6eb1d752f5569c7d87273de50f86596b4a56106e35d37e2206",
    ["resource/Leone Menu/skins/100.png"] = "6ace7b80348161ac0b086212194f94508fa8896a1cd6125f6b79cd98c3cbca0e",
    ["resource/Leone Menu/skins/101.png"] = "52b74c4e36e20bcb1ec6ce3af08c82cf21fd1e08b709fc74f07653eff025c3ed",
    ["resource/Leone Menu/skins/102.png"] = "f3c0a9098e66aff22605b55946fb8ec4ecb2f75204ba60c04e020df7c38920fe",
    ["resource/Leone Menu/skins/103.png"] = "7a54dc31dbbbf07c9d83bb4eade0bd474b74cf0c04fe6ea25be5ad45cf619508",
    ["resource/Leone Menu/skins/104.png"] = "45f563bb441a9081c5b24d070dc8235f6a4dab94934e2ba11a2da2bebf2494a9",
    ["resource/Leone Menu/skins/105.png"] = "30a78da0056f8d0c66b83b686d09f44f32ba0b7383434ee97f7ab15e4457506a",
    ["resource/Leone Menu/skins/106.png"] = "7d337cfde79ae1222df017fbf5bb7a3dd7d9de13dc8e36f4c13852591bc9bca2",
    ["resource/Leone Menu/skins/107.png"] = "295ff2eed4748e7823a1ee7380e4f1c94f53560e5073d78192a8bbba1620ff14",
    ["resource/Leone Menu/skins/108.png"] = "7f830db2213769b2c7c55e768f3deda7dfff5fee40a99594bbbe5408a28d83ca",
    ["resource/Leone Menu/skins/109.png"] = "d9fc453095c4c4eaf12566a59fd0b158363bc0f0b1f3a3550f80c78f9fa88769",
    ["resource/Leone Menu/skins/11.png"] = "31c8a07f93a363c71e6c175ca2a1ce636ae0d11cfb393c7b2fd87c07afdd6ebb",
    ["resource/Leone Menu/skins/110.png"] = "96bdeb60a78276d8abc9da1e1cee5f04a70d366adb37811354139bf80101eb77",
    ["resource/Leone Menu/skins/111.png"] = "c796592394c8d7754f2a7218013dbb77d0fda473b90535dd71fe4b404203fd44",
    ["resource/Leone Menu/skins/112.png"] = "9c4431b7e07e5fa71031dc054f14208812a28793961f9dfa5d644973048f353c",
    ["resource/Leone Menu/skins/113.png"] = "cb477006054b98b3ea2a068d64131b9ebaf31d3fc24fead45015431e796b8d04",
    ["resource/Leone Menu/skins/114.png"] = "0f867a7cb74d5f3a948e364bbbf44021dbf1fb70291cb0c86717feda865f9a92",
    ["resource/Leone Menu/skins/115.png"] = "0085791ab045a94626aa08deb071663981832aaed513f9c1641efedb1f9ae8ee",
    ["resource/Leone Menu/skins/116.png"] = "4b95ae6787588194b49f89a94dfaad8775cec8e29fb5f348edae2b6c6fbef0c1",
    ["resource/Leone Menu/skins/117.png"] = "b012a6af0933b45259d28c50277967bd9848e275cbfe2a77637ce0fbe3d586c7",
    ["resource/Leone Menu/skins/118.png"] = "40f1b685601a0744ecf6546409ae2ea203cc0db92efcbb7ccfb5d83d10c498b4",
    ["resource/Leone Menu/skins/119.png"] = "69ffa53827dcf2afe97c68cdbe2bc7bfa07e95400f9785eb432d4f7b691a420a",
    ["resource/Leone Menu/skins/12.png"] = "542c10a290bde97f302eb2b3f59be655232f47dfb06df81ecbf784f545610590",
    ["resource/Leone Menu/skins/120.png"] = "d57b7810fce25b3949ae66ed36dbcb0047b1075577451365fa19adcd0f549f68",
    ["resource/Leone Menu/skins/121.png"] = "d3941315b6429bebe696da455a9891aa0e1693335b5244e5c9a8116f810077ae",
    ["resource/Leone Menu/skins/122.png"] = "dd4079baa484465a934db446f053290bbb1c781b48a84dcc8dc4c771df62ee58",
    ["resource/Leone Menu/skins/123.png"] = "b3302da0a84c411ef7f8118460fec756577c79eaf3479de0463b7d0e99478ae9",
    ["resource/Leone Menu/skins/124.png"] = "5cc76532a63b17f00008dbe5993513ab2f2ef0d315d25a37794dfeb6d0232e5c",
    ["resource/Leone Menu/skins/125.png"] = "a34b6a23bcd4d678756f68e9b4df664f7e7a8156ebafad1e25fab0f945c61ea8",
    ["resource/Leone Menu/skins/126.png"] = "e50a05981c44de28409bef5aea21e9122faeead7f96575eb05fa6e00493086b1",
    ["resource/Leone Menu/skins/127.png"] = "9a63efcd6ac974e717d7ef200d4aa8bcb8673254b776fb7c103458c399e68969",
    ["resource/Leone Menu/skins/128.png"] = "d3a9db9293d02113115b24d834af9852a6e303137908f4a72538b80a8473c402",
    ["resource/Leone Menu/skins/129.png"] = "23c9d9909af2201a2df57d6f5b0785f7871111267ea55dbe0e6fd355191ec4b6",
    ["resource/Leone Menu/skins/13.png"] = "796e4d49f12879a0cb3979411b84cb5bcb70e03718f0bbeeefcb5ca39bd06231",
    ["resource/Leone Menu/skins/130.png"] = "d5363e78049f51a142f8c12d4d42e4e9d65bc9f63b7266fc8e35ffc132dd3883",
    ["resource/Leone Menu/skins/131.png"] = "332cf230a9e3d567d046c2eb434549b31593e1130bfa7fb328ae82c79a619acc",
    ["resource/Leone Menu/skins/132.png"] = "b99338c3f63fd973994fef395d2533120c32527668c0bd793b3f82e17db2f025",
    ["resource/Leone Menu/skins/133.png"] = "3b44cdf855f86c53f4eae98040ff07cbc14fae4d7a059645c44b8bebd36f236e",
    ["resource/Leone Menu/skins/134.png"] = "0e3adf0c03784fd93044cd15bc9549f7dff4993088a76e4f93b01c3227a50728",
    ["resource/Leone Menu/skins/135.png"] = "825afb8f1f28893e26f6af8b658eb390471b32d5bed8d7439f54be1ba79e20db",
    ["resource/Leone Menu/skins/136.png"] = "260345a320c7a2d1b76af3ddba830af35ba4c8cd8fb78e73739528376f486cfe",
    ["resource/Leone Menu/skins/137.png"] = "d25159977ea156e4d7d941b19bdc2bc37ac1a11fc48d7519bcf18ac87e4cda4b",
    ["resource/Leone Menu/skins/138.png"] = "f37aabf0e91825f6aa41e2bbd9de5ba2e8f76800b86777f4aca884d4ac6e35f5",
    ["resource/Leone Menu/skins/139.png"] = "267dbfc6d9f41c9705277c01a001c83b340b7fe514ebe7c4b7792ca26a133b51",
    ["resource/Leone Menu/skins/14.png"] = "40bab96bcfaa58eacc8b77069b41a66cd8160269ec6e86f15a38a6c156e67a5d",
    ["resource/Leone Menu/skins/140.png"] = "441bbf8b912789200ba6d94ccb57268e0d3b64a985217a163b16b7d42ca7d676",
    ["resource/Leone Menu/skins/141.png"] = "18bd363cb203244f75fc5bd609c7d4c121ef8ae181161bf406be3b22258b3f1e",
    ["resource/Leone Menu/skins/142.png"] = "d1c04224324a2752435cd26302ede7abc03a24ef8b208a08920aff62352d8e5f",
    ["resource/Leone Menu/skins/143.png"] = "8302ecd2d40635aa691c16868dba7f5dad8c843214ac1bb6df35e3ce757a6272",
    ["resource/Leone Menu/skins/144.png"] = "ca3e14ec6e98f0f649f139fff4f8dcd3cde78875a5b778a5278a7302a9a39fa3",
    ["resource/Leone Menu/skins/145.png"] = "a33d6ef026cc7b0c4449f05ceec51b838283fa94be01348560542c2ae66d4d32",
    ["resource/Leone Menu/skins/146.png"] = "bae3a9ed8f63e3b7fe149c497185bd329d5572b7b90dbcc7afd14260dad03bc7",
    ["resource/Leone Menu/skins/147.png"] = "9369b6f3d8cb67029508dd06292b41dd0bfb1c0620dfa662c7ef081ac97f4e0a",
    ["resource/Leone Menu/skins/148.png"] = "e0b8732e8795163e8d3b6da9db9cdb6102edf71b3b4ecd76f5dad6d795a2aa82",
    ["resource/Leone Menu/skins/149.png"] = "081e45624bb7bf4bdfa107d5d42d06ad3ba9d3d8e40ebd3f9d13d03fba21b174",
    ["resource/Leone Menu/skins/15.png"] = "16b2df5f18d477fe54ce5ae0699b8f765b7f588e1bfc502d913996f1e9c26913",
    ["resource/Leone Menu/skins/150.png"] = "53dd9a3f03e9298c5dea52cda1ca9f2960780ef314d57095970f158bab09a75a",
    ["resource/Leone Menu/skins/151.png"] = "a729d06efeeb20ffd3cd671e5ae5812d67bf407ee418f0950574bbc71988a579",
    ["resource/Leone Menu/skins/152.png"] = "ed2c762a23dfade7884a8c015aef4d765cc72f2361a13a60028fb578ec080d26",
    ["resource/Leone Menu/skins/153.png"] = "bef8b098a203922cabc6ae8141eb163ff98097b4392632f8e662a75cc6ed4b45",
    ["resource/Leone Menu/skins/154.png"] = "dd30ad817c40402f637ed9be9e16af40d7a6c885480d019bea6c97e68c250923",
    ["resource/Leone Menu/skins/155.png"] = "ee46b359843872b01c246011b8b0e92220cea262ae6e34e44e83a6c35b40f263",
    ["resource/Leone Menu/skins/156.png"] = "13e16d4d41e7a5d88cabf1c57cd1e6db147d34373e88bd71caaa2ed8231cc9bc",
    ["resource/Leone Menu/skins/157.png"] = "272a00af05063164d1df0741a5716191a3b61f1e20b6decf73434b48e5057e9c",
    ["resource/Leone Menu/skins/158.png"] = "a99d1efafb2bbd68c8eb09841bca66b560800daa699d04f092e39f93c9076e9f",
    ["resource/Leone Menu/skins/159.png"] = "375a17a5ff5370d25a0e724e3de624b4e7db76d776a3e00453b2e716fc62519a",
    ["resource/Leone Menu/skins/16.png"] = "b7ff23dec4bbb011ae663e9c3e5f38347e62b10925de1a67fc02ee3b026cd664",
    ["resource/Leone Menu/skins/160.png"] = "3ea78d343bd971919aed00cd32d52a9e24debfd1f7a4fe2447aed0c505145e5d",
    ["resource/Leone Menu/skins/161.png"] = "a2e23fec204c361755eedfcbb4345a04353d1ce77926ac143fd75bda985418eb",
    ["resource/Leone Menu/skins/162.png"] = "1711b1ea26389a5c30c77623209d540ca219fc74cbf1e4b729c00099d126243a",
    ["resource/Leone Menu/skins/163.png"] = "ce7f65204a83ec8cbb8978a954670a6ad5c00c07e41604ed9e6e9b35a01998db",
    ["resource/Leone Menu/skins/164.png"] = "974b693942fa30e9cc557d447bd141654a3e884b8fdeb328d3b5f38e593f155a",
    ["resource/Leone Menu/skins/165.png"] = "5b92a8cd2cd0988760370578f577a57340828b1aeb3d86a7873c69e94e8dd016",
    ["resource/Leone Menu/skins/166.png"] = "343f7dde871fffd9ea17bdcb79097589393fa0758656e60f6f0065c7062a072e",
    ["resource/Leone Menu/skins/167.png"] = "b7d01f47541cebfa870f793d2b715f4d5adbcfd890425ae0ea37280a8e007a12",
    ["resource/Leone Menu/skins/168.png"] = "9eff92a7ed139705badd0fcf298e7f6fb26f9d94286a6826f2c331f969455f31",
    ["resource/Leone Menu/skins/169.png"] = "ef45b9bf24a0611f222392d323156d547a2519c077c1606a93662c07bc547c77",
    ["resource/Leone Menu/skins/17.png"] = "17bf6bd04e0730c015aec97a176d8fc9ecb88508c6ae39af025f450cf16279c9",
    ["resource/Leone Menu/skins/170.png"] = "aa7d3c90eb64871e6ee544d038efd1a1238f659b34ffe8e6b6049f5c5d1e4396",
    ["resource/Leone Menu/skins/171.png"] = "ceac12cd52414da658f5e3818cdfa02545776f409a731fcc6545fb9b2bfd0288",
    ["resource/Leone Menu/skins/172.png"] = "139ace679fe4bc66d6535f6f84998fabce14851f586d8352b5ba052ff057e77c",
    ["resource/Leone Menu/skins/173.png"] = "17656eebcf944a287672ad26de18db7b67acbfb8970c87a2e4655b7cea5ffd66",
    ["resource/Leone Menu/skins/174.png"] = "0d3131df2cd511cbf59b0af14e5b30e71845e0194ccd7910034fb046d4aa1f3b",
    ["resource/Leone Menu/skins/175.png"] = "db2562c95df694f9d178704f5363bede49a83f5f9059df66a7bcac429345ca48",
    ["resource/Leone Menu/skins/176.png"] = "292716376344ee91f44dce3bc47f3b88f57241ac3cd8cb3ccee73b9a967b4a51",
    ["resource/Leone Menu/skins/177.png"] = "b6ea5de48e89eaa5251d61a5a0bf9f501a927f7d80ad23797067703e47609089",
    ["resource/Leone Menu/skins/178.png"] = "3931d5df1a6f2f2b555350001e340acbe5916d6c79b83023776e1c380a1babc4",
    ["resource/Leone Menu/skins/179.png"] = "08b341a3d9d358e718a3d15d8022def8452a33e937d8dfdfe9ecde06250de0ae",
    ["resource/Leone Menu/skins/18.png"] = "9263e8d1fb1e0d7fc0e30a97c633603e5655522bf91b7c618088a6164c53f390",
    ["resource/Leone Menu/skins/180.png"] = "118281be6720f97eff6ec9a4d3c09c6081ea261d849713b9e775273b87cf358b",
    ["resource/Leone Menu/skins/181.png"] = "d57f4343099e7d210c09c9bd1b8226f8ab289a56175a5eff5b695c919e33b2b5",
    ["resource/Leone Menu/skins/182.png"] = "a448e69094bd8d0f4ab500a65f12e3627a8f8687f5441d18034484b502f7656d",
    ["resource/Leone Menu/skins/183.png"] = "f0034be243d410c7639ed6901cda3aaef238d19d963174e92f31e2e5c76fa93c",
    ["resource/Leone Menu/skins/184.png"] = "b09609b20dd4830e2c623dee6c99fb1571f0d8d324f7c82494c62517fef6ae31",
    ["resource/Leone Menu/skins/185.png"] = "2c1d9e4150aae2af9a60ef98c87928c59646bddffe5d062f611c59be2fe92ee4",
    ["resource/Leone Menu/skins/186.png"] = "30b8e046b8f5d4df53f22c83d96c87dc1bab9947b00cbacf50e596b358751855",
    ["resource/Leone Menu/skins/187.png"] = "98d54967f8a343c8e68c6448d88156d16cd7a9f6a231544f5e035147451cac4f",
    ["resource/Leone Menu/skins/188.png"] = "957f5558f4f932ad5c23abee7924731f14efc0b4720f391b6e40998abba50c3d",
    ["resource/Leone Menu/skins/189.png"] = "2a27bbabb6f6a066968747342cff180e8eb077ce687d8a13ffce07fabb5be556",
    ["resource/Leone Menu/skins/19.png"] = "a83931f29814844bdec1388723de18dad3ef2d0ef725e7e0e6dd6357b1f1cef3",
    ["resource/Leone Menu/skins/190.png"] = "1796135f759bf3d1b597fd563764110a49b5c9610d79cb0c13b7ebd247306553",
    ["resource/Leone Menu/skins/191.png"] = "5db00110f4f2d7fc95014baab26f6683c6f77a648377dea5fed25e98622488eb",
    ["resource/Leone Menu/skins/192.png"] = "3d98d9c6fc374e766b8b7225ce18b379ef4783b08d4044841ad4823b03d24d70",
    ["resource/Leone Menu/skins/193.png"] = "1359dd8507b21878e208d201ef219fd462821c86632bb06e0b6d0e9273faca2f",
    ["resource/Leone Menu/skins/194.png"] = "fc788ca8a29430d25f46e93deec578f13797e86db87e5f1a1cb3e7ab85eb76ad",
    ["resource/Leone Menu/skins/195.png"] = "5f9e484274cbb8dcc118c1a78c7965971c98bda86435d49829823e56c399886f",
    ["resource/Leone Menu/skins/196.png"] = "739d4b5760542d0d2d717d3fa6ef04cbbd85d37aa4e0fdeac5d66c9b487e35e4",
    ["resource/Leone Menu/skins/197.png"] = "504f9b373d224a395136c713b3ee38c45ec735fe1985e1ddde344a6ee007dc75",
    ["resource/Leone Menu/skins/198.png"] = "658409dadbe1623d0decbd13c50e2f5c02285cfd654413040350ef347bd2ddc7",
    ["resource/Leone Menu/skins/199.png"] = "1aad0c48d77d0b4fcce8e8151e41e6c8d5922cee859347b5e114c91dc714dc78",
    ["resource/Leone Menu/skins/2.png"] = "7575bf97025db71cc3507f9a15d5eb0257fc63a0aecd6f3d698de9950928d027",
    ["resource/Leone Menu/skins/20.png"] = "df808b9f1c5d243a23b4b6551e500aa2458b9eb68d84afc64b4e78d54c1b15a4",
    ["resource/Leone Menu/skins/200.png"] = "7a4c05a2a6d45be9a5515fe066330fdd1d646911b4504830684f3440e0629cd7",
    ["resource/Leone Menu/skins/201.png"] = "4d70eb48db5ef7cf10d1bd201dcce1ba208dbe0de6b0345c82f1f5846c18a9f2",
    ["resource/Leone Menu/skins/202.png"] = "de706fdfc3906e5b8d7bbae0661ef2a809560222ff142491fff420b580afc516",
    ["resource/Leone Menu/skins/203.png"] = "6ea9c056f299ec035f64f3e5d06757a43dabc0d5bad46e9e8b3aaf20f1fb72c6",
    ["resource/Leone Menu/skins/204.png"] = "894665213c5b182103d2d83fb1ebde1b691e08bdd8cae605cedecf46f7149bf2",
    ["resource/Leone Menu/skins/205.png"] = "803d0668c798f6bed317b4447eb45f50137e8fbfeeace989e745a38d3d3e5c07",
    ["resource/Leone Menu/skins/206.png"] = "f5d8e212465da7a8afba2e5032c1c2f895383fe15a0743d6d4e931bbd8889158",
    ["resource/Leone Menu/skins/207.png"] = "564eaf8aac0ea26b34fe727988d6dba2da8e5c6781f8e887a854fdd4594e5894",
    ["resource/Leone Menu/skins/208.png"] = "bf68ab7515824221b854e8615c24170c7e1dd90e80133d967d85eb1288133e97",
    ["resource/Leone Menu/skins/209.png"] = "b8424ee783c520b0b3ba4ae7ffd6e8300a66f36f46621d57ba2170b4cc4f3063",
    ["resource/Leone Menu/skins/21.png"] = "36d33d2ae53f8c51e935bf7d3057d458a9bb9a7b8e4199c43fd70046f8c8dfc2",
    ["resource/Leone Menu/skins/210.png"] = "9ef4b2517b8b38b681355c088c7e1efc3205ad6ae2ee32eb0a4734349a6f2f4f",
    ["resource/Leone Menu/skins/211.png"] = "8ed7a9449a083f2481e5f949ab7fe2b490c811d9f5bfc89733c0ec570a0076ba",
    ["resource/Leone Menu/skins/212.png"] = "df8f287b572f9c71ee71b1dcf7b234ed16c7d2d6c8a8e285f8ea3a0a37bea3eb",
    ["resource/Leone Menu/skins/213.png"] = "991b08c580e774902b030e09e93565a8f5da91569e35be1cb8d62e73a024fe1a",
    ["resource/Leone Menu/skins/214.png"] = "c531c9faff99e281f1c5ac0cb59b571fa29369eb20de7e47d739820ae95f38be",
    ["resource/Leone Menu/skins/215.png"] = "59175b7968c2d5c470b4655470e12b86625aa5bf88e39e5d18b372720ab70c4f",
    ["resource/Leone Menu/skins/216.png"] = "c4dccf03b6df3bf62e914e84cc44733760a5c84798b0d0b0783d35eed799db98",
    ["resource/Leone Menu/skins/217.png"] = "48903caabf16d45a11ef6a7944a70d13807461ea285777ec872e05e56946f0a7",
    ["resource/Leone Menu/skins/218.png"] = "d681fb0d7bd0438f536c762fda1c0da72a4aa51740904a76886e22c8f4a7c8c4",
    ["resource/Leone Menu/skins/219.png"] = "48c0499657352e0836f16495565583668c436df6262cf3e5294786ed33959c4a",
    ["resource/Leone Menu/skins/22.png"] = "3c2b04e049170d325bf3061d4ea558f04011351a95b7a9d9884adefe0e7ec46d",
    ["resource/Leone Menu/skins/220.png"] = "7b38884c8291a543107db2c6eecb4dabb1dfa1ba261f0ec72de0785864bd9d95",
    ["resource/Leone Menu/skins/221.png"] = "0022e9854376b6068f05da73bd56a18688df72249314b9992ba7bd488d26e854",
    ["resource/Leone Menu/skins/222.png"] = "ad12b8d315ed062e7e367f2acd4947e940bf59e682dbff51f71192252a01f2a4",
    ["resource/Leone Menu/skins/223.png"] = "d734b162a9357d35320335541e9768ecb2d161274708260d3e36244a4acd996f",
    ["resource/Leone Menu/skins/224.png"] = "e9fa02a9beb1ce594a856a0b439c437c60d90bf020945eefa3bfe13c97b2a25d",
    ["resource/Leone Menu/skins/225.png"] = "947931e907e0f4f9a905fb831e222f7d446ad8dd33d20e176eb9d5ce71c8a11d",
    ["resource/Leone Menu/skins/226.png"] = "644e2acc06d0f7cc496f57c85a372b4f056ed0986463eece9e29c480269a89c5",
    ["resource/Leone Menu/skins/227.png"] = "1d6b2b630b0130fdd47ceb91356378975a3a508a6a330f4f31279779068b0257",
    ["resource/Leone Menu/skins/228.png"] = "000677e790c3c64771d6892f7a35f1ef9923b6a64ee690eccc59b20d1f69835a",
    ["resource/Leone Menu/skins/229.png"] = "f1a4996ce40e2ee312a7f5b66c09f6bd954e4b8b84cfd3fa636488fa1b3778a6",
    ["resource/Leone Menu/skins/23.png"] = "b2422a86a4848f9005624a0f9dd470940e56baa7c85fda9985c04b54a25d7b4a",
    ["resource/Leone Menu/skins/230.png"] = "78897d3391cb7079bb56cd5a08f9e43f6ed1faefd4642af26141a6f03d076358",
    ["resource/Leone Menu/skins/231.png"] = "ec3ccca4da4e31623fb4c8ad3d8aed0e2372b8d2ab98555dfbf6af1a33339da9",
    ["resource/Leone Menu/skins/232.png"] = "f21b3cf735a3ec7a2e138f17065bd366f0d4c8726223e7c03bfd3744068fadfb",
    ["resource/Leone Menu/skins/233.png"] = "7d7b3bd31a288db165eac2d668f196e93f4e336d4ba71e0628f8237aba681242",
    ["resource/Leone Menu/skins/234.png"] = "d9229dcd047daec2d24589ee34d446626965dff72231fd8feb4893b794bd5943",
    ["resource/Leone Menu/skins/235.png"] = "f456018e9c8fdf2bafee53fa5175bc1e3648ece8ebaf501e04d287ce9a969b39",
    ["resource/Leone Menu/skins/236.png"] = "867fb33bcd1b5cd1865c38bc518ebc21b6637e68062d049cff879a51bd2e2de8",
    ["resource/Leone Menu/skins/237.png"] = "6932d006ce149788235f2ad2101c5bd2bb738d96e6d14edb1200153a05a0bcb3",
    ["resource/Leone Menu/skins/238.png"] = "7ce3c8ab2dc110c475ddaa5c88bb50105a6dd4e5bf19040c472d322c640bb0c7",
    ["resource/Leone Menu/skins/239.png"] = "a7bad4fca0d5d174756f2146fce9f9344c270ee0339bfd4c15cd3b8b140c523d",
    ["resource/Leone Menu/skins/24.png"] = "b04543a043bf83b5acb8ba640da5dcf2a35cc04296487cfd5fde2f8fad9d021b",
    ["resource/Leone Menu/skins/240.png"] = "550340a6658ee0f2a4472ac0adda59dfa75a22a67fa21d5285b7ddc4c3720d5c",
    ["resource/Leone Menu/skins/241.png"] = "5e71cd66a795e0ef410c9c1da05a5c0334c1205b8143ddf1df83bb61577171d4",
    ["resource/Leone Menu/skins/242.png"] = "21cf693104bba4784170ff2b773dd71f125f3fccbd7abde87c237f0e15ee09ee",
    ["resource/Leone Menu/skins/243.png"] = "c70a7e26384b17b3ce6472db896b8dd9b4eac318428df914b09940dcf70d29e6",
    ["resource/Leone Menu/skins/244.png"] = "cfd197db803445d1aa3448866f9a2386afb82f3826dc31a44f0e2704de8d8174",
    ["resource/Leone Menu/skins/245.png"] = "47f5982ee92beeee26dc43ea6a0050af2ebac3e363eeb6705033b8d2fc4dd766",
    ["resource/Leone Menu/skins/246.png"] = "692b8fb6e24d746af7025005298d6931c0ba0eb4d75827349378209f67a28c4e",
    ["resource/Leone Menu/skins/247.png"] = "634a1bc12e6e5495f4cf4d803c5a20e1d30393a40b4a217773bc8f603bdb7d00",
    ["resource/Leone Menu/skins/248.png"] = "d9b7de625472d006adb97fb84e6ab011a7d8229646c70762a52329908fb946e6",
    ["resource/Leone Menu/skins/249.png"] = "2303064f9bbb84c047064ffc07c05da41d13b4329653923ccc2de7ad53ac8036",
    ["resource/Leone Menu/skins/25.png"] = "e90a354044600dc518ea8e9e5290fdd24881180b5258ed37475c62f66a70f344",
    ["resource/Leone Menu/skins/250.png"] = "3f8795250a31b97ea7d56f785d37403174c9300e4e04aa9d82f1a8ced887f6a9",
    ["resource/Leone Menu/skins/251.png"] = "c7b2caac67cbcd8ac5ef1dd5e8818f921f506698c3714565c9d9e176720f844d",
    ["resource/Leone Menu/skins/252.png"] = "4244f464b61f8f6ff43c278fb5871415cf499ea6793720aa838a85c67b75a169",
    ["resource/Leone Menu/skins/253.png"] = "98b2452714991ab80a2167d8190406ccd05f1844ae417b9d609a75c61373c092",
    ["resource/Leone Menu/skins/254.png"] = "2e381389e558dfdbf2e70435892806ca871fedfde0d7bc89c07817ca481017b9",
    ["resource/Leone Menu/skins/255.png"] = "6ca3af17cd8e90ca3ceb0895a11a6741bbee87fc08794af4ee9e5c21aa900f85",
    ["resource/Leone Menu/skins/256.png"] = "832168ecf84968e00811bb6c93eea4efd5eee26e0dcc8436fe1ca3ab3b89f56a",
    ["resource/Leone Menu/skins/257.png"] = "73c0e072d30dbac9559a6bdc1644afd3de87aef154683ef5a64cbb2aacb93bf0",
    ["resource/Leone Menu/skins/258.png"] = "203b836e16e95dad054c705e58f0eb37a83d38e97a3ce29a4347b10ff10cfd63",
    ["resource/Leone Menu/skins/259.png"] = "2bd9411ed7a3dfd30a6054a9d672290d63c27506881afb73e83eda3f1ad7ca73",
    ["resource/Leone Menu/skins/26.png"] = "d305ce05f32a27eae5f3662473372b04e1c636f5b670e9b6f0544927aa8a29fa",
    ["resource/Leone Menu/skins/260.png"] = "8be1913f5cdf44bcc67041f2d1700f47e71802ec448131e99b533902cae61c9f",
    ["resource/Leone Menu/skins/261.png"] = "0908f023e220badae4f86f3a4ad7ab477d7cacd20857dca465ad04996285cc3f",
    ["resource/Leone Menu/skins/262.png"] = "6eea5e14a6119d6f550ef36d6cbf07697fb70d204667acc3663c0984fdba9a5f",
    ["resource/Leone Menu/skins/263.png"] = "df63f524efeadf08ef10036abb10b79d541e2e9a89f52ad5eef60975d347dab1",
    ["resource/Leone Menu/skins/264.png"] = "e86c8f8e7e8e6956a5e9fe1ca28c954fc277a826a47182ecda9d70dc0c3ba20b",
    ["resource/Leone Menu/skins/268.png"] = "95311aec2bd60c637ef7ffb881bcfa42af5125d647a2a8e52230e073efa56d8b",
    ["resource/Leone Menu/skins/269.png"] = "4f40d7fe7b844539a6ceda50c2db19672458fde9b82435bfcf63545488f55d23",
    ["resource/Leone Menu/skins/27.png"] = "d989c2da198a26fd0dd7ba2571374398e17fb81201c30075133ed4d977e0144b",
    ["resource/Leone Menu/skins/270.png"] = "b334ac85cd268475c2d590255c434b5bbe57e47398e67b2f9fba4885f40de7a0",
    ["resource/Leone Menu/skins/271.png"] = "e4c96dae3093c699e6b5027b882f7fda5bd34c8de3af94bcb45379c062b11c29",
    ["resource/Leone Menu/skins/272.png"] = "2d702d1817c17c6b122a38b8d7119bf674f5ce3e899e8f14c579af3db6eff363",
    ["resource/Leone Menu/skins/273.png"] = "89001a4e53a001b6e4fd1e88584463ca8829dc3f032c0ded7af40fc4565c043f",
    ["resource/Leone Menu/skins/28.png"] = "5b3bcddd1b179d76aacf75c1259e7e62241075ad7c0a559ee898c89717f2bb0e",
    ["resource/Leone Menu/skins/289.png"] = "6a6dadf4e66c255766cb526f157dca5f70375aa3b94f5ecb3457c4051d269fd3",
    ["resource/Leone Menu/skins/29.png"] = "77e11da82269e8ce6849bf9dfbcd97d0124eab324b40e0b90e3b4bc1e91eea2d",
    ["resource/Leone Menu/skins/290.png"] = "6f3e2b0782b535dabcd26c3c266063d1aa4fc68417582f2bd92c8ec8bc836a5a",
    ["resource/Leone Menu/skins/291.png"] = "7b35dfdbec4b5e2922479cc69e91d20ef041bca46feaa69b0f315567bfec9480",
    ["resource/Leone Menu/skins/292.png"] = "2038645eecce8010a96c53250d900e2b303b27ebb145a0771041e47bcc22edd6",
    ["resource/Leone Menu/skins/293.png"] = "7c617fe51dcc0e997c45e664a59b2fe10cdf1a5889ccf214d5b9c6876942f8df",
    ["resource/Leone Menu/skins/294.png"] = "fdbc45f89b70d7fd82de0e982fb33320c27163486b713ddc53091b4dadb15169",
    ["resource/Leone Menu/skins/295.png"] = "973e098783ec4c5c879c796098e6ec78a7f2afa8c9eb5cbb75763aef160bde70",
    ["resource/Leone Menu/skins/296.png"] = "61e4d763987e65d43bfeaa1b3e96ccd91953cc6f7ad8e5e77082cce8f4a288dd",
    ["resource/Leone Menu/skins/297.png"] = "13d7d270122a65634a932003bf95ecf2997a37cb1f2a2150055c7361dde8eaf2",
    ["resource/Leone Menu/skins/298.png"] = "d682e10ec11c807f039597e061c019900bb4642d1042b3b97a2ad8f861ec12e0",
    ["resource/Leone Menu/skins/299.png"] = "0ea8a06467beef07d27b3a14bab4e28e0414ff9bb31f7b2229fde9944eb0cce8",
    ["resource/Leone Menu/skins/3.png"] = "7173eae56db88f6f3c786ae8e22fb7fcf9f5ea7c60b1d8ac55ab7bd5a839974f",
    ["resource/Leone Menu/skins/30.png"] = "1c8b197b254fb1b288716f55752cb282d1b310da64473f0dd58a1b083ef57053",
    ["resource/Leone Menu/skins/31.png"] = "b7806c529719a4ccfa59e5d4fe8926fe9aeb74e5c08f9f7dbc17cf9a9601b819",
    ["resource/Leone Menu/skins/32.png"] = "1cb14edc6558864c924f653572e02eedc26db8ed99896d7158e77cd66b461c82",
    ["resource/Leone Menu/skins/33.png"] = "fabd2ba7d7e0ceb33a1c8f4f43f7dee516206339a1995d6c610c8f8ef660813a",
    ["resource/Leone Menu/skins/34.png"] = "5cd29be82399703cd8c046f09a8bee9cbaa0ca1f6f7d33c4f23a77c01a8f21e9",
    ["resource/Leone Menu/skins/35.png"] = "73f79ca345f9a62bf6a0c95a158a03b17fe933ffc238da2c61b03bb8f0f703e6",
    ["resource/Leone Menu/skins/36.png"] = "240aeb4a925c752f21983adfa6fc6acb52905f9e690d503cbc346809292b3ab1",
    ["resource/Leone Menu/skins/37.png"] = "bb82e47e307b8bfd6d08bf329b0e98e5eadc13fef87f43ec5f365b822b0c6f0c",
    ["resource/Leone Menu/skins/38.png"] = "6cd9602e9d2e954d862066637f4fd6eab24b4afa7afaeb108b7a70c4e290b86a",
    ["resource/Leone Menu/skins/39.png"] = "489baa0379d9b70d375fb77447bd0f8c96279fdbd877b2920d2d4277db79b244",
    ["resource/Leone Menu/skins/4.png"] = "09f6d1056aeef19a2fe8046b471f83e3e9b8ba348504de8eb8f101ddc599c7ab",
    ["resource/Leone Menu/skins/40.png"] = "bb39014d9ff900392290da46b669029b0bb17b1f24c7fd06622c937e02d4ff5f",
    ["resource/Leone Menu/skins/41.png"] = "d784553595b3dd2dc7f3d8d066c872b8a04c7a490353f2bcb08e2b98bb1a02cd",
    ["resource/Leone Menu/skins/42.png"] = "e05438f4e419a3e95af1b5e614e253b2776759e6ae0aa1cbff19a2e211dd1569",
    ["resource/Leone Menu/skins/43.png"] = "125fbce82e588b9f5f3653ee8afc3b53684df823ebcbe9e77fc50277b63e1c73",
    ["resource/Leone Menu/skins/44.png"] = "d6eb9738380b3244d66b25692f15a09e619feebe9c96468095f02daa65919b80",
    ["resource/Leone Menu/skins/45.png"] = "2b4f47f47cb9c3e299df7e138e5f1b4c6956c0b723cff072c647c608637dd043",
    ["resource/Leone Menu/skins/46.png"] = "7acf08b27e1d722b392ce261790b0d9480aac30985ce353a56c31b3bf6aabddd",
    ["resource/Leone Menu/skins/47.png"] = "8aea80e66925ee76ff781e9cef4faab140b82cfa5932301116e4e7b301c4372b",
    ["resource/Leone Menu/skins/48.png"] = "c64cf328ad30f071799ca713ac2774d2e14caaa9cba51bfd48290ee77daf2f6e",
    ["resource/Leone Menu/skins/49.png"] = "a084a114b4a57c269953ad35699e821a296930f7727c554be1bf5e5ce3c51771",
    ["resource/Leone Menu/skins/5.png"] = "7b0adb1b746bc8b42bb0d9aeae19c56fad263158c6f9ba2956bbe35f9042e180",
    ["resource/Leone Menu/skins/50.png"] = "f8a97a81a289669972b36e0c170b85fff5f4d812f8dd5aa77df9f32ff353eca6",
    ["resource/Leone Menu/skins/51.png"] = "7cd0d75d7c54e51843b13be0ced2bf568f238d2b88d234addacc1689e8165270",
    ["resource/Leone Menu/skins/52.png"] = "df531d021d9d74d27d8787933c1a88f1f551e570a15cf3e9fe96bceedbff4df5",
    ["resource/Leone Menu/skins/53.png"] = "79ed80f7d4fca74c9e4c52d531a6800091da8520c0a69aae0ca8950634b8f42f",
    ["resource/Leone Menu/skins/54.png"] = "5c5e96d424b9f22bca7049b45f11069d95fa8e97194de58369792dce863f8a78",
    ["resource/Leone Menu/skins/55.png"] = "32f0528e8a20919cd9b18c6bf575289acceb645d43c486d9359cbd082d9b81f7",
    ["resource/Leone Menu/skins/56.png"] = "4d15f62c336f27b2e21233f8f150fbc367cda8b288f69b104db82a2fd295396c",
    ["resource/Leone Menu/skins/57.png"] = "a3599620e4e220008cfdddd029f827c2bdd2784a36e2acb5ec5c56dd8852eef1",
    ["resource/Leone Menu/skins/58.png"] = "5bb8954782ae31ef41ca74f137e31833e48e1b5aaaa19112ca62bda0b2c0bf66",
    ["resource/Leone Menu/skins/59.png"] = "861879e7e7c2c3164d8478a6243f9337bbbb0d00bffc0a57f408015944d26af8",
    ["resource/Leone Menu/skins/6.png"] = "72cb660c453f5b3e6b791efa3cc821300c8e400d5f7c6fdf87f3ba811ec6688c",
    ["resource/Leone Menu/skins/60.png"] = "485174d250898be17ddb659c2bb64de8b676276c7424e9eaa48db2ba86b84e36",
    ["resource/Leone Menu/skins/61.png"] = "dea99995096bdda3b123538ab311bb6ca0726daf929070af1cf4d7b4ceb45971",
    ["resource/Leone Menu/skins/62.png"] = "35ca7ea2ff430eeef4ade2e11428b108d07584faf3ab2abd69d0c75b192e6f68",
    ["resource/Leone Menu/skins/63.png"] = "a7b047043a3f278b463623ef379360d702446d900d22257844937373ca76c369",
    ["resource/Leone Menu/skins/64.png"] = "d3f8eeb0217f6739014c295c2cd0d05abc27667f16621288e833128b9bd8a66d",
    ["resource/Leone Menu/skins/65.png"] = "22fb6e454918e776cb0242b2e0fb78f7881acee05a160533ffb7b79cf0f3b291",
    ["resource/Leone Menu/skins/66.png"] = "87fb87fc55d87ca53bf3aa9acc4537fcf5b3e34a08959f2c4206159c565a1db4",
    ["resource/Leone Menu/skins/67.png"] = "d65dd57d1c898c163ed856b8ea9292a6811e0f1b49a88c7c2482373b5f1e66a3",
    ["resource/Leone Menu/skins/68.png"] = "f278c3f18dc95523f0e3f46baa30d89365c9c6bed1dab247f674b1688cdf6f5c",
    ["resource/Leone Menu/skins/69.png"] = "ec427ad2d714d22f5d38a20bfe2c0fa2c1bb2193e89b89b883f6a741a3fd73d5",
    ["resource/Leone Menu/skins/7.png"] = "1fea278fac2cbb4d7d63fd7db98fe46ad75979e55b81587860a7adc9bcd4768b",
    ["resource/Leone Menu/skins/70.png"] = "fdbbee8054af3a7ee70f6c459948756271508ff28ec33eb7c2ccdadd4461113f",
    ["resource/Leone Menu/skins/71.png"] = "5a6c037913b86b3a6e20847e43411a1c3fafe13b1947a252ff4686102a47b18c",
    ["resource/Leone Menu/skins/72.png"] = "f639c30d2ca0308b3b0d2525800b497ac166fb114530e88c8cf260cc355db5c7",
    ["resource/Leone Menu/skins/73.png"] = "55ec3e928be7142f65d493f4f50622c1ce85dcf1ca193e210415d4f7be81bb33",
    ["resource/Leone Menu/skins/75.png"] = "9c93f46996fa0edbfbac1569d3594abd20815e65ebe09bff8b16db03c5b1d245",
    ["resource/Leone Menu/skins/76.png"] = "e56a155b99183487da45c5917d6afab3ec1753621fed2e898e0ef4cd16388578",
    ["resource/Leone Menu/skins/77.png"] = "ea9fb066e64ee7d6160eead4f92dd6ea4d9791831e5c3959300968f190e61b6c",
    ["resource/Leone Menu/skins/78.png"] = "7b6933cc8d0ca9becc66d17c2e3ee7a77147165e56069684755a8d9e9d7aefae",
    ["resource/Leone Menu/skins/79.png"] = "f07163f2ad8477d0ef93a9cdc2b59ad2649644124585286fe073aa5919dd6c4d",
    ["resource/Leone Menu/skins/8.png"] = "941e03be81e3216f377472c8ebcd0bb2a5a9670772cbc2cb3bdbfc44eb62d8f9",
    ["resource/Leone Menu/skins/80.png"] = "b3e82e3d8aa80ed73a0aae2ebee4ec196101d7463922200e620311b4f4adc5a3",
    ["resource/Leone Menu/skins/81.png"] = "8b849fba22ad0e379f36791f26422f2b3904d3c63e9ae29a87da8ae699473259",
    ["resource/Leone Menu/skins/82.png"] = "1b94ff1f6452d3be995649a4ed9f01ae5f68cf87d15bcd18438147952e326842",
    ["resource/Leone Menu/skins/83.png"] = "53056ab9aa10ceaf6d23b2f5c6994a1197ce6c8458c688ea143412de86bd4d72",
    ["resource/Leone Menu/skins/84.png"] = "9219beced28aa2f376191dc054f2b6da650964ee7d34ce5a3d968620c9a1ef3f",
    ["resource/Leone Menu/skins/85.png"] = "85884dba2d6a5f758bbe843b15d5d2b5b79e5f7778f6b46bc0ad30027baef2d4",
    ["resource/Leone Menu/skins/86.png"] = "2d7f46904312ee0fc055f107990cc11637b2f4b9d4479ba5ff93320316472e0c",
    ["resource/Leone Menu/skins/87.png"] = "b2ffcbb770d663ff9c97647ca7837b7d78e7547130c53f11fc1f5de53a09f277",
    ["resource/Leone Menu/skins/88.png"] = "508869349c0ac6264d9f3a6349160a1afa2481d8a687ef0ab545672ff4b8866c",
    ["resource/Leone Menu/skins/89.png"] = "9bbdbe99128e4f72ab9c8cb479e342d43baa1914d7c29d7b53934345f299b63b",
    ["resource/Leone Menu/skins/9.png"] = "486c6a61c4bc7baa9ac7ccb37c9f0d51a980e762e1d128efb4c2048f987701a7",
    ["resource/Leone Menu/skins/90.png"] = "4949e397eecd8e37fe8527ace268af163d7ae00c991311f2bbc0950dc0f55901",
    ["resource/Leone Menu/skins/91.png"] = "fbdf4d6b38efcb4a9121d64ac601010d0eebe7dcde3270520781811f1689171d",
    ["resource/Leone Menu/skins/92.png"] = "15caa444b09b18e9b772b92f93ccfee04cf05d47d3fb6dc34a6669eb0827dbee",
    ["resource/Leone Menu/skins/93.png"] = "47a56ee304cfcaec4871d1ad8c58e0f67bfa6461f837ecaeb20d721e3a4c2ffc",
    ["resource/Leone Menu/skins/94.png"] = "a3a48d2eb11bb4512df946d51192166ab34048c2ac68e3101a228996083a01cb",
    ["resource/Leone Menu/skins/95.png"] = "171ba7216e7351f86f6750a89c39f1f028ba4a487338b2221083624f853f0204",
    ["resource/Leone Menu/skins/96.png"] = "d2fac26595d8f1a7e94856e3e90cb8b375798905e2d2b486040b7a1a9d83139d",
    ["resource/Leone Menu/skins/97.png"] = "44278857f7054add79fd9cb9c70b3628f34cb8d682d681f4d11acd430ba71881",
    ["resource/Leone Menu/skins/98.png"] = "3786ceb48ef069801e3797bb970e7b1095efa82bd24ed5398ac98c8ee6acdebd",
    ["resource/Leone Menu/skins/99.png"] = "ae10aefb34af9f93f1a4e71440f175ff0e532b3f8edef47bece75ff69a6f7d7d",
    ["resource/Leone Menu/Sniperwarning.mp3"] = "f0d9e1db55d578504b54b752b113b2c2ca91937594edc19247c0f2a3947a9654",
    ["resource/Leone Menu/tshirt.png"] = "27393db39381a38dc1bae7d9bbeaf6d10ea1d93480162f9d3f52cb05fade7021",
})
if not ready then
    package_check.recover("1.2.9", "f466338d1a1733d28b303f42001cdc878ac57f80e6ed54d7db29883863bc7a08", mismatch)
    return
end
return require('src.main')
