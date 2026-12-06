# Known limit: work does not survive a page reload

Measured on the deployed bundle:

```
filesystem backends in bambustudio.js:
  47  MEMFS
   0  IDBFS / NODEFS / PROXYFS

indexedDB references: 0
write locations: /home/web_user, /tmp/door
```

The app runs on an **in-memory filesystem**. Close or refresh the tab and the loaded
project is gone — models, plate state, unsaved changes.

## Why this is a limit and not a bug to fix

Persisting would mean mounting IDBFS and calling `FS.syncfs` on unload. That is a real
change to the port, not a configuration toggle, and it interacts with the worker
threads and the preloaded file tree the build sets up. Doing it blind would risk the
bundle that currently works.

So the honest position: **export what you need before closing the tab.**

## What survives

| Thing | Survives reload | Where it lives |
| --- | --- | --- |
| loaded models / plate / unsaved edits | **no** | MEMFS in the tab |
| exported G-code | yes | browser downloads |
| UI preferences (a few) | partly | localStorage (1 reference found) |
| cloud session | yes | the agentd child, not the tab |

The last row is the important one and it follows from the architecture: the Bambu
session lives in the forked agentd process on the server, so a reload does not sign
the user out. Only the editing state is lost.

## What to tell a user

> 刷新或关闭标签页会丢掉当前工程。需要保留就先用「文件 → 导出」保存；登录状态不受影响。

## If persistence is wanted later

The shape of the work: mount IDBFS at the app root, `FS.syncfs(false, cb)` on a timer
and on `beforeunload`, and a first-run `syncfs(true, cb)` to load it back. Test it
against the same probe used elsewhere — load a model, reload, check the plate.
Until that exists, this file is the accurate statement of the behaviour.