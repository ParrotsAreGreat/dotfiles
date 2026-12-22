-- Hyprland config for the LOGIN SCREEN only (greetd runs it as the `greeter` user).
-- Installed to /etc/greetd/rice-greeter/hyprland.lua by greeter/install.sh.
-- Your normal desktop config is hypr/hyprland.lua; nothing here touches it.
--
-- It shows the Quickshell greeter (greeter/quickshell/shell.qml). When you log
-- in, the greeter quits, this Hyprland exits, and greetd starts your session.

-- Same monitor layout as hypr/hyprland.lua, so the mouse moves the right way:
-- Samsung on the left, the side monitor on its right.
hl.monitor({ output = "desc:Samsung Electric Company Odyssey G40B HNMX406578", mode = "1920x1080@240", position = "0x0", scale = 1 })
hl.monitor({ output = "desc:Hewlett Packard HP Z24n CN47200DGK", mode = "1920x1200@60", position = "1920x0", scale = 1 })
hl.monitor({ output = "desc:Microstep MSI MAG245R 0x00000223", mode = "preferred", position = "1920x0", scale = 1 })

-- The greeter user can't read your home folder, so the cursor is copied to
-- /var/lib/rice-greeter/icons by install.sh.
hl.env("XCURSOR_PATH", "/var/lib/rice-greeter/icons:/usr/share/icons")
hl.env("XCURSOR_THEME", "Bibata-Modern-Loji")
hl.env("XCURSOR_SIZE", "24")

hl.config({
    input = {
        kb_layout = "no",
        sensitivity = -0.3,
        accel_profile = "flat",
    },
    animations = { enabled = false },
    decoration = { blur = { enabled = false } },
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,
        background_color = "#050101",
        disable_hyprland_guiutils_check = true,
    },
    ecosystem = {
        no_update_news = true,
        no_donation_nag = true,
    },
})

hl.on("hyprland.start", function()
    -- @USER@ is replaced with your user name by install.sh.
    hl.exec_cmd([[sh -c 'XDG_CACHE_HOME=/tmp/rice-greeter-cache RICE_GREETER_USER=@USER@ qs -p /etc/greetd/rice-greeter/shell.qml; hyprctl dispatch "hl.dsp.exit()"']])
end)
