pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.Models
import qs.services
import qs.utils

Searcher {
    id: root

    readonly property string currentNamePath: `${Paths.state}/wallpaper/path.txt`
    readonly property string livePathPath: `${Paths.state}/wallpaper/live-path.txt`
    readonly property string liveWallpaperCommand: `${Paths.home}/.local/bin/caelestia-live-wallpaper`
    readonly property list<string> smartArg: GlobalConfig.services.smartScheme ? [] : ["--no-smart"]
    readonly property string fallback: Quickshell.shellPath("assets/wallpaper.webp")
    readonly property string selectedCurrent: liveWallpaperPath || actualCurrent

    property bool showPreview: false
    readonly property string current: showPreview ? previewPath : actualCurrent
    property string previewPath
    property string actualCurrent
    property string liveWallpaperPath: ""
    property bool previewColourLock
    property bool pendingPreviewClear

    function isVideo(path: string): bool {
        return /\.(mp4|m4v|mkv|webm|mov|avi|wmv|flv|mpg|mpeg|ts|m2ts|ogv)$/i.test(path);
    }

    function getCategoryFor(w: FileSystemEntry): string {
        let category = w.parentDir.slice(Paths.wallsdir.length + 1);
        if (category.includes("/"))
            category = category.slice(0, category.indexOf("/"));
        return category;
    }

    function setRandom(): void {
        liveWallpaperPath = "";
        Quickshell.execDetached([root.liveWallpaperCommand, "--random", ...smartArg]);
    }

    function setWallpaper(path: string): void {
        if (isVideo(path)) {
            liveWallpaperPath = path;
            previewColourLock = false;
            pendingPreviewClear = false;
            Colours.showPreview = false;
            Quickshell.execDetached([root.liveWallpaperCommand, "--set", path]);
            return;
        }

        const changed = path !== selectedCurrent;
        liveWallpaperPath = "";
        actualCurrent = path;
        if (Colours.scheme === "dynamic" && changed)
            previewColourLock = true;
        Quickshell.execDetached([root.liveWallpaperCommand, "--image", path, ...smartArg]);
    }

    function preview(path: string): void {
        if (isVideo(path)) {
            previewPath = "";
            showPreview = false;
            Colours.showPreview = false;
            return;
        }

        previewPath = path;
        showPreview = true;

        if (Colours.scheme === "dynamic")
            getPreviewColoursProc.running = true;
    }

    function stopPreview(): void {
        showPreview = false;
        if (previewColourLock)
            pendingPreviewClear = true;
        else
            Colours.showPreview = false;
    }

    onPreviewColourLockChanged: {
        if (!previewColourLock && pendingPreviewClear)
            Colours.showPreview = false;
    }

    list: [...wallpapers.entries, ...videos.entries]
    key: "relativePath"
    useFuzzy: GlobalConfig.launcher.useFuzzy.wallpapers
    extraOpts: useFuzzy ? ({}) : ({
            forward: false
        })

    IpcHandler {
        function get(): string {
            return root.selectedCurrent;
        }

        function set(path: string): void {
            root.setWallpaper(path);
        }

        function list(): string {
            return root.list.map(w => w.path).join("\n");
        }

        target: "wallpaper"
    }

    FileView {
        path: root.livePathPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.liveWallpaperPath = text().trim()
        onLoadFailed: root.liveWallpaperPath = ""
    }

    FileView {
        path: root.currentNamePath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let wall = text().trim();
            if (!wall) {
                wall = root.fallback;
                Quickshell.execDetached(["caelestia", "wallpaper", "-f", root.fallback, ...root.smartArg]);
            }
            root.actualCurrent = wall;
            root.previewColourLock = false;
        }
        onLoadFailed: {
            root.actualCurrent = root.fallback;
            root.previewColourLock = false;
            Quickshell.execDetached(["caelestia", "wallpaper", "-f", root.fallback, ...root.smartArg]);
        }
    }

    FileSystemModel {
        id: wallpapers

        recursive: true
        path: Paths.wallsdir
        filter: FileSystemModel.Images
    }

    FileSystemModel {
        id: videos

        recursive: true
        path: Paths.wallsdir
        filter: FileSystemModel.Files
        nameFilters: ["*.mp4", "*.m4v", "*.mkv", "*.webm", "*.mov", "*.avi", "*.wmv", "*.flv", "*.mpg", "*.mpeg", "*.ts", "*.m2ts", "*.ogv"]
    }

    Process {
        id: getPreviewColoursProc

        command: ["caelestia", "wallpaper", "-p", root.previewPath, ...root.smartArg]
        stdout: StdioCollector {
            onStreamFinished: {
                Colours.load(text, true);
                Colours.showPreview = true;
            }
        }
    }
}
