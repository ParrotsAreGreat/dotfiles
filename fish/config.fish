if status is-interactive
# Commands to run in interactive sessions can go here
end
# rice: the active theme's prompt colours, if a theme has been applied
if test -f ~/.local/state/rice/starship.toml
    set -gx STARSHIP_CONFIG ~/.local/state/rice/starship.toml
end
starship init fish | source
# rice: the active theme's fetch (logo + colours); hyfetch until a theme is applied
if test -f ~/.local/state/rice/fastfetch.jsonc
    fastfetch --config ~/.local/state/rice/fastfetch.jsonc
else
    hyfetch
end
