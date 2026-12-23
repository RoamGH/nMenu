-- About nMenu (vMenu's About menu): version, credits, the server's info message and website.

local UI = nMenu.UI

nMenu.AddModule('main', 200, function(main)
    UI.Sub(main, 'About nMenu', 'Information about nMenu.', function(menu)
        UI.Disabled(menu, 'nMenu Version', 'nMenu, a vMenu clone for Roam.', nMenu.Version)
        UI.Disabled(menu, 'Based On vMenu', 'nMenu is based on vMenu by Tom Grobbe: https://github.com/TomGrobbe/vMenu', 'Tom Grobbe')
        UI.Disabled(menu, 'GTA VI Code', 'Game calls (spawning, weapons, mods, weather, teleports, noclip, outfits) come from the '
            .. 'gta6-trainer by the GTA VI Save Editor project.', 'gta6-trainer')
        UI.Disabled(menu, 'Server Info', nMenu.Config.server_info_message)
        local url = nMenu.Config.server_info_website_url
        if url and url ~= '' then UI.Disabled(menu, 'Server Website', url, url) end
    end)
end)
