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
