"""What a signed-in device hears and sends, and what an administrator gets back."""
import io, json, uuid, zipfile

from plugin_tests.limits import App, PASSWORD, until


def check(jellyfin):
    path = "/everyfin/api/debug/1/"

    def open_app(name, client):
        jellyfin.call("POST", "/Users/New", {"Name": name, "Password": PASSWORD})
        return App(jellyfin, name, client=client)

    def hear(app):
        until(lambda: app.messages, "a change to debug information", seconds=10)
        assert app.messages.pop(0)[1] == {"Everyfin": "debug"}
        return app.ask("GET", "/everyfin/api/about")[1]["features"]["debug"]

    tv, other = open_app("debug-tv", "Everyfin video"), open_app("debug-other", "Everyfin")
    end = jellyfin.call("POST", path + "start", {"hours": 1, "selected": [str(uuid.UUID(tv.id))]})["until"]
    offer = hear(tv)
    assert offer["on"] and offer["until"] == end and 0 < offer["remainingMs"] <= 3600000
    batch = {"period": offer["period"], "stream": str(uuid.uuid4()), "number": 1, "text": "Film on a TV\n"}
    for _ in range(2):
        assert tv.ask("POST", path + "batch", batch) == (200, {"state": "ok"})
    assert jellyfin.call("POST", path + "stop")["until"] is None
    assert not hear(tv)["on"]
    assert tv.ask("POST", path + "batch", batch)[0] == 404
    devices = jellyfin.call("GET", path + "status")["devices"]
    status, headers, data = jellyfin.ask(path[1:] + "download", Authorization=jellyfin.identity())
    assert status == 200 and headers["Content-Type"] == "application/zip"
    with zipfile.ZipFile(io.BytesIO(data)) as reports:
        assert json.loads(reports.read("devices.json")) == devices
        name = devices[0]["file"]
        assert sorted(reports.namelist()) == [name, "devices.json"]
        assert reports.read(name) == batch["text"].encode()

    assert not other.messages
    jellyfin.call("POST", path + "start", {"hours": 24})
    assert hear(tv)["on"] and hear(other)["on"]
    assert not jellyfin.call("DELETE", path + "reports")["devices"]
    assert not hear(tv)["on"] and not hear(other)["on"]
    for app in (tv, other):
        assert not app.messages
        app.line.close()
        jellyfin.call("DELETE", f"/Users/{app.id}")
