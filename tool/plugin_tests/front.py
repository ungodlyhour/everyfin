"""Where the server's own address leads: plugin/Everyfin/Front. It is on at the end, for the update and for a server in a folder of its
address, which tool/test_plugin_in_jellyfin.py looks at then."""
BROWSER = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36"
# How Jellyfin's own apps for Android and for computers call themselves. They need the page that is there without the plugin.
APPS = [f"{BROWSER.replace('X11; Linux x86_64', 'Linux; Android 16; wv')}", "JellyfinDesktop/2.1.0 (Linux; x86_64) Chrome/140.0.0.0"]


def look(jellyfin, path="", method="GET", name=BROWSER):
    """Where a browser is led from this address, and for how long."""
    status, headers, _ = jellyfin.ask(path, method, User_Agent=name)
    return status, headers["Location"], headers["Cache-Control"]


def check(jellyfin):
    def expect(what, found, expected):
        assert found == expected, f"{what}: expected {expected!r}, found {found!r}"

    def turn(is_on):
        expect("saving", jellyfin.call("POST", "/everyfin/api/settings/front", {"isOn": is_on}), {"problem": None})

    def see_pages():
        """Jellyfin's own page with whatever belongs to it, and what is no page."""
        return [jellyfin.ask(path, User_Agent=BROWSER)[::2] for path in ("web/", "web/index.html", "web/config.json", "web/nothing.js", "health", "robots.txt")] + [look(jellyfin, "web")]

    without, pages = (302, "web/", None), see_pages()
    expect("the address, before anybody has set something", look(jellyfin), without)
    turn(True)
    expect("the address, turned on", look(jellyfin), (302, "everyfin/", "no-store"))
    expect("the address for apps of Jellyfin", [look(jellyfin, name=name) for name in APPS] + [look(jellyfin, method="HEAD")], [without] * 3)
    expect("Jellyfin's own page", see_pages(), pages)
    turn(False)
    expect("the address, turned off", look(jellyfin), without)
    turn(True)
