# Bibata-Modern-ASCII cursor

Bibata Modern (built from upstream main on 22 Dec 2026, GPL-3.0, by Abdulkaiz Khatri, github.com/ful1e5/Bibata_Cursor)
with ASCII colours: black fill, white outline, the loading spinner in white and grey.
`render.json` is the only change from upstream.

Rebuild (needs node and `pip install clickgen`):

    git clone --depth 1 https://github.com/ful1e5/Bibata_Cursor.git
    cd Bibata_Cursor
    cp ~/dotfiles/rice/themes/ascii/cursor/render.json .
    npm install
    npx cbmp render.json
    ctgen configs/normal/x.build.toml -p x11 -d bitmaps/Bibata-Modern-ASCII -n Bibata-Modern-ASCII
    cp -r themes/Bibata-Modern-ASCII ~/.local/share/icons/
