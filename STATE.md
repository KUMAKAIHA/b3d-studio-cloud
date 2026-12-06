# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 19:30 CST

## MILESTONE 134: a model loaded onto the plate with no file dialog at all

The file picker was documented as the one step needing a human. It is no longer
required, and the route was read out of the picker's own implementation rather than
guessed.

### The picker is just a writer

`page-bridge-web.js:514` — when the user chooses files it does:

```js
FS.mkdirTree(dir);
var buf = await files[i].arrayBuffer();
FS.writeFile(dir + "/" + files[i].name, new Uint8Array(buf));
names.push(files[i].name);
return stringToNewUTF8(names.join("
"));
```

**Write the bytes into MEMFS, hand back the names.** The dialog exists only to obtain
bytes; the app never sees it, only the path.

### What was done instead

```js
var r = await fetch("/testmodel/cube20.stl");
var buf = new Uint8Array(await r.arrayBuffer());
FS.mkdirTree("/home/web_user/Uploads");
FS.writeFile("/home/web_user/Uploads/cube20.stl", buf);      // -> {size: 1309}
```

then the app's own command (`GUI_App.cpp:5717`):

```js
w.wx.postMessage(JSON.stringify({
  sequence_id: 2, command: "homepage_open_recentfile",
  data: { path: "/home/web_user/Uploads/cube20.stl" }
}));                                                          // -> {sent:true, frame:1}
```

Result: the green cube appears on the textured PEI plate, the plate auto-zooms to fit it,
and the slice button is now enabled instead of greyed out.

### One detail that mattered

The first attempt reported `{sent:false}` because the loop skipped frames with
`display === "none"`. After a project opens, **every** frame is hidden or narrow — but the
app still receives script messages from them. Dropping the visibility filter made it send
(`frame: 1`). *Whether a frame is drawn has nothing to do with whether its `wx` works.*

### So the automation story is now

| Step | How | Needs a human |
|---|---|---|
| first-run wizard | click `a.NormalBtn` / `div.NormalBtn` in frames | no |
| open a project | `homepage_newproject` command | no |
| load a model | write to MEMFS + `homepage_open_recentfile` | **no** |
| slice | canvas button via mouse event, or the command channel | no |
| sign in | ticket to `/cloud-login/callback` | yes — needs a real account |

The only genuine human dependency left is an account.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| full GUI reached by clicking | wizard + plater, screenshots |
| **model loaded onto the plate** | **yes, no dialog, screenshot** |
| official closed plugin (server) | done, ticket callback verified |
| multi-account isolation | measured |
| low memory | 64.4 MiB idle |
| CI -> wasm bundle | run 47714180209 in progress (~47 min) |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait for the bundle. Then switch, accept, and read the app's own plugin verdict.

## BLOCKED
A real ticket or a real account for sign-in. That is now the only one.