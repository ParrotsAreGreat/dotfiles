# Bibata-Modern-Dusk cursor

Bibata Modern (built from upstream main on 28 Dec 2026, GPL-3.0, by Abdulkaiz Khatri, github.com/ful1e5/Bibata_Cursor)
with Pink Dusk colours: indigo fill, pink outline, the loading spinner in pink and sky blue.
`render.json` is the only change from upstream.

Rebuild (needs node and `pip install clickgen`):

    git clone --depth 1 https://github.com/ful1e5/Bibata_Cursor.git
    cd Bibata_Cursor
    cp ~/dotfiles/rice/themes/winter-dusk/cursor/render.json .
    npm install
    npx cbmp render.json
    ctgen configs/normal/x.build.toml -p x11 -d bitmaps/Bibata-Modern-Dusk -n Bibata-Modern-Dusk
    cp -r themes/Bibata-Modern-Dusk ~/.local/share/icons/
