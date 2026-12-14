# change_user DOES write to disk - and my own probes left the evidence

`docs/password-login-wrong-session.md` said `change_user` does not persist: "conf files stay at the
768-byte template, count of files >768 bytes stayed 0". That check was wrong, and the files that refute it
have timestamps from my own probe runs.

## What the session directories actually contain

Counting every agent config by hash:

    md5 afa0b321dc8e9f03287464a779daf4e7   200 files   768 B   the preseed template, unchanged
    md5 3305dba0e2778e1be5abf5c7a4447225     2 files   400 B   s000095, s000100
    md5 be4ae016053ead4f155999a20739f06f     1 file    368 B   s000102
    md5 daae81b6d78729ace6fe95821bfc91d9     1 file    400 B   s000105

    2026-12-14 07:32:13   400 B   s000095
    2026-12-14 07:33:41   368 B   s000102
    2026-12-14 07:34:28   400 B   s000105
    2026-12-07 18:19:51   768 B   preseed

Those three timestamps are exactly when I ran `change_user` with a fake payload
(`{token: "tk_probe", refresh_token: "rt_probe", name: "PROBE_NAME"}`) while testing the session-isolation
question. So the call did write the config - it just wrote a worthless one.

## Why the size shrinks rather than grows

38% of the file is printable, and there are no plaintext field names: the config is an encrypted blob, not
a readable key/value store. A real credential adds token material, but a **bogus** one replaces a
template that presumably carries a full (if stale) structure with a blob holding almost nothing - hence
368-400 bytes instead of 768.

Which means the acceptance rule I wrote earlier ("the file must grow past 768 bytes") is the wrong shape
entirely. Size is not the signal. The signal is that a session's config hash changes away from the
preseed hash AND the session reports `user_info` as something other than -1.

## The corrected acceptance

    before: 200 sessions share md5 afa0b321, and user_info is -1 everywhere
    after a real sign-in, in the signed-in session's own directory:
      - conf md5 differs from afa0b321
      - the session's `user_info` returns a body, not -1
      - `query_bind` is no longer 404

and the same three checks decide whether copying that directory over `/var/lib/b3d/preseed/` is
worthwhile. Copying a 400-byte blob produced by a probe would make every future session start in the
broken state - which is the trap this document exists to prevent, since three such files already sit in
the agents directory from my own testing.

## Cleanup this implies

s000095, s000100, s000102 and s000105 hold probe-written configs. They are inert (no live process, and
the preseed is untouched), but they should not be mistaken for evidence of a sign-in, and they are exactly
what a future reader would misread as "someone logged in successfully".