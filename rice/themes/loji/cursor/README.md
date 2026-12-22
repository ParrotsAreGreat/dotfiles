# Bibata-Modern-Loji cursor

Bibata Modern (v2.0.6, GPL-3.0, by Abdulkaiz Khatri, github.com/ful1e5/Bibata_Cursor)
with Loji colours: black fill, `#D42A2A` outline, the loading spinner in two reds.
`render.json` is the only change from upstream.

Rebuild (needs node and `pip install clickgen`):

    git clone --depth 1 https://github.com/ful1e5/Bibata_Cursor.git
    cd Bibata_Cursor
    cp ~/dotfiles/rice/themes/loji/cursor/render.json .
    npm install
    npx cbmp render.json
    ctgen configs/normal/x.build.toml -p x11 -d bitmaps/Bibata-Modern-Loji -n Bibata-Modern-Loji
    cp -r themes/Bibata-Modern-Loji ~/.local/share/icons/
