# 12. connections

Programs here use the network from your browser. A browser lets them read only from sites that permit it.

## GitHub

Click [GitHub](<!GitHub>) to sign in. It shows a code, which you enter at github.com. Then choose the repositories that this page can use.

After that, `cosmic git clone`, `cosmic git push` and `cosmic git pr` work as you. [cosmic git](/docs/help/git.md) lists all commands. You can clone a public repository without a sign-in. A program can use the API of GitHub too, with the variable `GITHUB_TOKEN`.

## keys

The browser stores each key outside the machine. A program has only the name of a key, such as `key:api.openai.com`. When the program sends this name to that host, the browser replaces it with the key.

You can add a key for any host. Click [Add a key for api.example.com](<!win write 12-connections.md/ctl "hidden api.example.com sk- Type a key of Example">) to see how. A field for the key appears above this text. If you have no key, click [Remove the field](<!win write 12-connections.md/ctl hidden>). The line behind the first button is:

```sh
win write 12-connections.md/ctl "hidden api.example.com sk- Type a key of Example"
```

It has the name of a window, the host, the start of a key, and the words in the field. A program then sends the header `authorization: Bearer key:api.example.com`.

## your own network

[Tailnet](<!win run Tailnet>) makes this page a machine of your [Tailscale](https://tailscale.com) network. Click `Join`, and approve the machine at the address that appears. The page joins again each time it loads, until you click `Leave`. `Tailnet --help` explains how to join with a key or at another server.

Programs also find the tailnet as files in `/net/tailnet`: `cat /net/tailnet/status` shows the state, and `ls /net/tailnet/peers` the machines.

Programs and agents then reach your other machines by name, for example with `cosmic fetch http://NAME`. [cosmic tailscale](/docs/help/tailscale.md) shows the machines and the way to each one. If one of them is an exit node, programs can reach all sites through it.

## lock your files

Type `Lock` in the tag at the top and press Enter. The first time, this only creates a passkey. Once your password manager has saved it, type `Lock` again: the page asks for the passkey, locks the files, and then asks for it each time it loads.

- **Without the passkey, nobody can open your files. There is no recovery.**
- If this browser already uses a passkey for the page, `Lock` uses the same one. If that passkey is gone and the files are not locked, `Lock new` creates another one.
- The first lock copies all files, so it needs as much free space as they take.
- Later, `Lock` ends all programs and locks the page again.
- In the app for the Mac, Touch ID or the password of the Mac takes the place of the passkey, so the first `Lock` locks the files at once. Only that Mac can open the files: a backup on another Mac does not help. Compiled copies of your programs, and the names of the commands and programs that ran, stay readable outside of the lock. Claude Code and Antigravity also keep their own copies of your conversations with them in the home folder of the Mac. Your keys stay in the keychain of the Mac.

## speed

The page records how long its work takes, in the file `/disk/measures.db`. [Measure](<!Measure>) shows a report. If something is slow, ask an agent why: it can read the same records. To delete them, run `rm /disk/measures.db` and load the page again.

## when something is wrong

[Info](<!Info>) shows the versions, your system, the disk, the connections and the last errors. It has no keys, only the names of their hosts, and it sends nothing. Read it, then copy it into your report.

You know the whole page now. Keep [all commands and keys](commands.md) for reference, and return to [the start](~/home.md) when you like.
