pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import qs.utils

// File search for the launcher (`>file <query>`).
// Searches the home directory with fd; an empty query lists recently used files.
Singleton {
    id: root

    readonly property int maxResults: 50
    readonly property int maxRecent: 30

    property list<var> results: []
    property list<var> recent: []
    property bool searching: false
    property string currentQuery

    function transformSearch(search: string): string {
        return search.slice(`${GlobalConfig.launcher.actionPrefix}file `.length).trim().replace(/\s+/g, " ");
    }

    // Called whenever the launcher text changes while in file mode
    function setSearch(search: string): void {
        const query = transformSearch(search);
        if (query === currentQuery)
            return;

        currentQuery = query;
        debounce.restart();
    }

    function open(path: string): void {
        Quickshell.execDetached(["xdg-open", path]);
    }

    // Opens the default file manager with the item selected (org.freedesktop.FileManager1)
    function reveal(path: string): void {
        Quickshell.execDetached(["dbus-send", "--session", "--type=method_call", "--dest=org.freedesktop.FileManager1", "/org/freedesktop/FileManager1", "org.freedesktop.FileManager1.ShowItems", `array:string:${toUri(path)}`, "string:"]);
    }

    function toUri(path: string): string {
        return "file://" + path.split("/").map(encodeURIComponent).join("/");
    }

    function makeEntry(path: string, isDir: bool): var {
        const clean = path.endsWith("/") && path.length > 1 ? path.slice(0, -1) : path;
        const slash = clean.lastIndexOf("/");
        const name = clean.slice(slash + 1);
        const dir = clean.slice(0, slash) || "/";
        return {
            path: clean,
            name,
            dir: Paths.shortenHome(dir),
            isDir,
            icon: iconFor(name, isDir),
            onClicked: list => {
                list.screenState.launcher = false;
                root.open(clean);
            },
            onRevealed: list => {
                list.screenState.launcher = false;
                root.reveal(clean);
            }
        };
    }

    function iconFor(name: string, isDir: bool): string {
        if (isDir)
            return "folder";

        const dot = name.lastIndexOf(".");
        const ext = dot > 0 ? name.slice(dot + 1).toLowerCase() : "";
        if (["png", "jpg", "jpeg", "gif", "webp", "svg", "bmp", "avif", "heic", "tif", "tiff", "ico"].includes(ext))
            return "image";
        if (["mp4", "mkv", "webm", "mov", "avi", "m4v", "flv", "wmv"].includes(ext))
            return "movie";
        if (["mp3", "flac", "ogg", "opus", "wav", "m4a", "aac"].includes(ext))
            return "music_note";
        if (ext === "pdf")
            return "picture_as_pdf";
        if (["zip", "7z", "rar", "tar", "gz", "xz", "zst", "bz2", "tgz"].includes(ext))
            return "folder_zip";
        if (["doc", "docx", "odt", "rtf", "txt", "md", "epub"].includes(ext))
            return "description";
        if (["xls", "xlsx", "ods", "csv"].includes(ext))
            return "table";
        if (["ppt", "pptx", "odp"].includes(ext))
            return "slideshow";
        if (["qml", "js", "ts", "tsx", "jsx", "py", "rs", "go", "c", "h", "cpp", "hpp", "java", "kt", "sh", "fish", "lua", "json", "toml", "yaml", "yml", "html", "css", "scss"].includes(ext))
            return "code";
        if (["iso", "img", "appimage", "deb", "rpm"].includes(ext))
            return "deployed_code";
        return "draft";
    }

    // Lower is better: matches on the file name beat matches on the path, shallow beats deep
    function rank(entry: var, words: list<string>): real {
        const name = entry.name.toLowerCase();
        const query = words.join(" ");
        let score = 0;
        if (name === query)
            score -= 1000;
        else if (name.startsWith(query))
            score -= 500;
        else if (name.includes(query))
            score -= 250;
        for (const w of words)
            if (!name.includes(w))
                score += 100;
        score += entry.path.split("/").length * 10;
        score += entry.path.includes("/.") ? 50 : 0;
        score -= entry.isDir ? 5 : 0;
        return score + entry.name.length * 0.1;
    }

    function handleOutput(text: string, query: string): void {
        if (query !== currentQuery)
            return;

        const words = query.toLowerCase().split(" ");
        const home = Paths.home;
        const entries = [];
        for (const line of text.split("\n")) {
            if (!line)
                continue;
            const isDir = line.endsWith("/");
            const entry = makeEntry(line, isDir);
            // fd matched the longest word on the name; the other words must appear in the path
            const rel = entry.path.slice(home.length).toLowerCase();
            if (words.every(w => rel.includes(w)))
                entries.push(entry);
        }

        entries.sort((a, b) => rank(a, words) - rank(b, words));
        results = entries.slice(0, maxResults);
        searching = false;
    }

    function parseRecent(xml: string): void {
        const items = [];
        const re = /<bookmark\s+href="file:\/\/([^"]+)"[^>]*?(?:visited|modified)="([^"]+)"/g;
        let m;
        while ((m = re.exec(xml)) !== null) {
            let path;
            try {
                path = decodeURIComponent(m[1]);
            } catch (e) {
                continue;
            }
            items.push({
                path,
                time: Date.parse(m[2]) || 0
            });
        }

        items.sort((a, b) => b.time - a.time);
        const seen = new Set;
        const out = [];
        for (const i of items) {
            if (seen.has(i.path))
                continue;
            seen.add(i.path);
            out.push(makeEntry(i.path, false));
            if (out.length >= maxRecent)
                break;
        }
        recent = out;
    }

    onCurrentQueryChanged: {
        if (!currentQuery) {
            fd.running = false;
            results = [];
            searching = false;
        }
    }

    Timer {
        id: debounce

        interval: 120
        onTriggered: {
            fd.running = false;
            const query = root.currentQuery;
            if (!query)
                return;

            const longest = query.split(" ").reduce((a, b) => b.length > a.length ? b : a, "");
            fd.query = query;
            fd.command = ["fd", "--ignore-case", "--fixed-strings", "--absolute-path", "--color=never", "--max-results=400", "--exclude=node_modules", "--exclude=.git", "--exclude=.cache", "--exclude=Trash", "--exclude=drive_c", "--exclude=.local/share/Steam", "--", longest, Paths.home];
            root.searching = true;
            fd.running = true;
        }
    }

    Process {
        id: fd

        property string query

        stdout: StdioCollector {
            onStreamFinished: root.handleOutput(text, fd.query)
        }
    }

    FileView {
        id: recentFile

        path: `${Quickshell.env("XDG_DATA_HOME") || `${Paths.home}/.local/share`}/recently-used.xbel`
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.parseRecent(text())
    }
}
