local Config=require('src.core.Config')
local R=require('src.core.Rules')
local default_roster=require('src.core.AllianceRoster')
local Http=require('src.utils.AsyncHttpRequest')
local json=require('dkjson')
local U={version='1.2.8',runtime=5,status='Menu update check pending',skins_status='Using bundled alliance skins',busy=false,skins_busy=false}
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
