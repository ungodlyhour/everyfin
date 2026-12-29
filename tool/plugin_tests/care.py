"""What the people on either side of a choice can see, and what everybody else cannot."""
import json, secrets, urllib.error, urllib.request, uuid

API = "/everyfin/api/care/1"
EMPTY = {"people": [], "helpers": []}


def check(jellyfin):
    def expect(what, found, expected):
        assert found == expected, f"{what}: expected {expected!r}, found {found!r}"

    def ask(header, path, method="GET", body=None):
        request = urllib.request.Request(jellyfin.server.url + path, method=method, headers={"Authorization": header, "Content-Type": "application/json"},
                                         data=None if body is None else json.dumps(body).encode())
        try:
            with urllib.request.urlopen(request, timeout=60) as answer:
                return json.load(answer)
        except urllib.error.HTTPError as error:
            return error.code, error.read()

    def add(name):
        password = secrets.token_urlsafe(9)
        person = jellyfin.call("POST", "/Users/New", {"Name": name, "Password": password})["Id"]
        header = f'MediaBrowser Client="plugin-test", Device="Screen", DeviceId="care-{person}", Version="1"'
        token = ask(header, "/Users/AuthenticateByName", "POST", {"Username": name, "Pw": password})["AccessToken"]
        return uuid.UUID(person).hex, f'{header}, Token="{token}"'

    rose, owner = add("Rose")
    kim, helper = add("Kim")
    tom, other = add("Tom")
    me, person = f"{API}/me", f"{API}/people/{rose}"
    choice = {"helpers": [kim], "rev": ""}

    saved = jellyfin.call("PUT", person, choice)
    expect("the choice", saved["helpers"], [kim])
    expect("the helper", ask(helper, me), {"people": [{"name": "Rose", "id": rose}], "helpers": []})
    expect("one person", ask(helper, person), {"name": "Rose", "id": rose})
    expect("whose page it is", ask(owner, me), {"people": [], "helpers": ["Kim"]})
    expect("somebody else", ask(other, me), EMPTY)
    expect("who is told to ask", [ask(who, "/everyfin/api/about")["features"]["care"]["on"] for who in (helper, owner, other)], [True, True, False])
    hidden = ask(other, f"{API}/people/{uuid.uuid4().hex}")
    expect("a missing account", hidden[0], 404)
    expect("somebody else's page", ask(other, person), hidden)
    expect("only an administrator can change the choice", ask(helper, person, "PUT", {"helpers": [tom], "rev": saved["rev"]})[0], 403)

    jellyfin.call("PUT", person, {"helpers": [], "rev": saved["rev"]})
    expect("taken off", [ask(helper, me), ask(owner, me), ask(helper, person)], [EMPTY, EMPTY, hidden])
    jellyfin.call("PUT", person, choice)
    policy = jellyfin.call("GET", f"/Users/{kim}")["Policy"]
    jellyfin.call("POST", f"/Users/{kim}/Policy", policy | {"IsDisabled": True})
    expect("a disabled account", ask(owner, me), EMPTY)
    jellyfin.call("DELETE", f"/Users/{kim}")
    again, new = add("Kim")
    expect("another account of the same name", [ask(new, me), ask(owner, me), ask(new, person)], [EMPTY, EMPTY, hidden])
    for account in (rose, again, tom):
        jellyfin.call("DELETE", f"/Users/{account}")
