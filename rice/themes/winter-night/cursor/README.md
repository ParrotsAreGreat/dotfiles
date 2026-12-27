# Bibata-Modern-Lantern cursor

Bibata Modern (built from upstream main on 28 Dec 2026, GPL-3.0, by Abdulkaiz Khatri, github.com/ful1e5/Bibata_Cursor)
with Lantern Night colours: navy fill, ice-blue outline, the loading spinner in ice blue and lamp yellow.
`render.json` is the only change from upstream.

Rebuild (needs node and `pip install clickgen`):

    git clone --depth 1 https://github.com/ful1e5/Bibata_Cursor.git
    cd Bibata_Cursor
    cp ~/dotfiles/rice/themes/winter-night/cursor/render.json .
    npm install
    npx cbmp render.json
    ctgen configs/normal/x.build.toml -p x11 -d bitmaps/Bibata-Modern-Lantern -n Bibata-Modern-Lantern
    cp -r themes/Bibata-Modern-Lantern ~/.local/share/icons/
