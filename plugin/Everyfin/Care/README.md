# Who looks after whose home page

An administrator can look after anyone's home page. They can also name people to help with one person's page, in the dashboard or through the API. This gives those people no say over who else may help.

## What an app hears first

In [`about`](../../../docs/plugin.md#what-an-app-asks-first), `features.care` has version 1.

| [Example](../../examples/about) | `on` | `administrator` | `looksAfter` | `hasHelpers` |
| --- | --- | --- | --- | --- |
| [Kim looks after Rose's page](../../examples/about/with-care.json) | true | false | true | false |
| [Rose has help](../../examples/about/with-helpers.json) | true | false | false | true |
| [An administrator](../../examples/about/with-care-for-all.json) | true | true | true | false |
| [Somebody else](../../examples/about/without-care.json) | false | false | false | false |

Both `looksAfter` and `hasHelpers` can be true. Administrators always have `looksAfter`. When `on` is false the app need ask nothing else.

## What each person can see

All addresses below start with `/everyfin/api/care/1/`.

- `GET me` gives two lists in name order. [`people`](../../examples/care/me.json) has the name and ID of each other person whose page the caller may look after. [`helpers`](../../examples/care/helpers.json) has just the names of people chosen for the caller. Administrators appear there only if explicitly chosen. Both lists can be [empty](../../examples/care/neither.json).
- `GET people/<id>` gives just the [name and ID](../../examples/care/person.json) if the caller may look after this person's page. A missing account and a refusal both give an empty 404.

## What an administrator can change

As for limits, an API key can use these two addresses. Everybody else gets a 403 whatever ID they ask about.

- `GET people` lists [all accounts](../../examples/care/people.json), each with the IDs of their chosen helpers and a `rev` for that choice.
- `PUT people/<id>` replaces the helpers of this person alone. Send the [new list](../../examples/care/set.json) with the `rev` last seen for them. The answer is their updated entry from `people`. To take everybody off send an empty list.

`rev` is a string. Send it back unchanged. A new account starts with `""`. The first change gives `"1"`, the next `"2"` and so on for this person alone. Removing the last helper still advances the counter. Choices saved before there were counters keep their old revision (the sorted IDs joined with dots) until the first change.

A missing list or revision, a repeated ID or choosing the person themselves gives a 400. A missing account or a new choice involving a disabled account gives a 404. An old `rev` gives a 409. Ask again before changing anything. The dashboard saves only the people whose choices changed and checks all of them before saving any.

## When it counts

Ask `HomeCare.MayLookAfter(who, whom)` on every request, with the signed-in person's ID and the ID of the person whose page it is. A saved answer from `about` cannot grant access. A helper cannot pass on the right to look after somebody else's page.

The plugin keeps the account IDs and revision counters in its settings. Names, administrator rights and whether both accounts are enabled come from Jellyfin each time. Disabling an account suspends the choice until it is enabled again. An administrator can still remove it meanwhile. Deleting an account ends it even if someone takes the same name.
