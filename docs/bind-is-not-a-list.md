# `bind` is not the printer list, and the plugin is packed so its routes cannot be read

Two corrections to the previous round, both found by looking instead of assuming.

## `bind` is a device-pairing call, not a list

`docs/...` and the acceptance script treated `bind` returning -1 as "the printer list is empty". Reading
the handler shows something else:

    else if (cmd == "bind") {
        // payload = dev_ip \t dev_id \t dev_model \t sec_link \t timezone [\t improved]
        auto p = proto::split(payload, '\t', 6);
        int rc = -1;
        if (p.size() >= 2) { ... rc = api.bind(agent, dev_ip, dev_id, ...) }

So `bind` pairs ONE printer given its IP and id, and returns -1 simply because it was called with no
payload. The empty reply was never evidence about a list.

## The listing paths answer 404 - and the plugin cannot be read to find the right ones

    query_bind  -> 0 \t 404 \t {"error_msg":"404 Route Not Found"}
    my_message  -> -1 \t 404 \t "404 page not found"

`query_bind` goes through `api.query_bind_status`, so the plugin builds that path itself. The obvious next
step - read the route names out of libbambu_networking.so - does not work:

    strings | grep b3d_cloud_      -> 0 matches
    strings | grep -i bambu        -> 134 matches
    nm -D | grep ' T '             -> 0 exported functions
    strings | grep -E 'UPX|upx'    -> _Upx, upx6, UPXcZ, UPx8

The library is UPX-packed (22,376,696 bytes, no readable .rodata). Its route strings are not available to
`strings`, which is why the 65 `b3d_cloud_*` symbols that exist at runtime appear nowhere in the file.

## What the command-by-command picture actually says

Running one command per line and grouping by whether it needs the server:

    local state, no network      version 02.09.02.50
                                 host https://bambulab.cn
                                 is_login 1
                                 user_name 17673095233
                                 user_id 682368263
                                 login_info {name: KUMAKAIHA, avatar: /b3d-avatar/...}

    public endpoints, no auth    device_region {storeRegion:CN, vdc:us}
                                 studio_info_url https://api.bambulab.cn/.../slicer/resource

    requires authentication      user_info   -1 \t -1
                                 user_tasks  -1
                                 my_message  -1 \t 404
                                 query_bind   0 \t 404

That split is the whole story of this deployment: identity is read from a local file, and every call that
would prove it fails. It matches `docs/seed-never-refreshed.md` (the seed is a template, never a
credential) without needing any new cause.

`user_info -1` is the sharper diagnosis than `server_connected 0`: the plugin has an access token slot it
cannot fill, so it refuses before a request is made - rather than making one and being rejected.

## Consequence for the acceptance script

`deploy/pw/accept-printers.mjs` prints `bind` and calls a -1 an empty list. That line is wrong and is fixed
with this document: the honest acceptance is `user_info` returning something other than -1 (authentication
works) and `query_bind` returning a body rather than 404 (the listing route answers). Until a real
sign-in, both are expected to fail, and the script says so instead of implying a list.