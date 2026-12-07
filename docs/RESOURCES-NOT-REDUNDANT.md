# Correction: the on-disk resources tree is load-bearing, not redundant

In milestone 144 I wrote that `resources` in the site directory was "redundant for normal
operation" because the access log showed zero requests for it. **That was wrong, and the
reason is instructive.**

## The mistake

```
docker logs b3d-cloud | grep -c "resources/web"   ->  0
```

I read `docker logs`, which shows **stdout**. nginx writes its access log to a file:

```
/var/log/nginx/access.log
192.168.100.203 - - "GET /bambu/resources/web/homepage3/home.html HTTP/1.1" 200 34169
```

So zero in stdout meant "nginx does not log to stdout here", not "nobody asked for these".

## What is actually true

Loading the app and opening a project produced **116 HTTP requests** under `/resources/` and
`/bambu/resources/`:

```
/bambu/resources/web/homepage3/left.html?lang=zh_CN
/bambu/resources/web/homepage3/home.html?lang=zh_CN
/bambu/resources/web/homepage3/css/common.css
/bambu/resources/web/homepage3/css/left.css
...
```

and both the aliased and unaliased forms answer 200:

```
/bambu/resources/web/homepage3/home.html   200
/resources/web/homepage3/home.html         200
```

## Why both copies exist, and neither is spare

| Copy | Serves |
|---|---|
| inside `bambustudio.data` | the C++ side reading resources through MEMFS (`resources_dir()`) |
| the on-disk `resources/` tree | **wxWebView pages, over HTTP** — 116 requests on a single project open |

They serve different consumers, which is why both are shipped. Removing the disk copy would
break every wxWebView page, exactly as the comment in `wasm.yml` warned.

## The transferable lesson

A count of zero from `docker logs` is not evidence of zero traffic. It is evidence that the
process does not write that line to stdout. **Check where a log actually goes before reading
its absence as an absence of events.**