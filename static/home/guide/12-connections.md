# 12. connections

Programs here use the network from your browser. A browser lets them read only from sites that permit it.

## GitHub

Click [GitHub](<!GitHub>) to sign in. It shows a code, which you enter at github.com. Then choose the repositories that this page can use.

After that, `cosmic git clone`, `cosmic git push` and `cosmic git pr` work as you. [cosmic git](/docs/help/git.md) lists all commands. You can clone a public repository without a sign-in. A program can use the API of GitHub too, with the variable `GITHUB_TOKEN`.

Click [Pulls](<!Pulls>) for the open pull requests. Click a number there, or hold Cmd and click one in any text, such as #7285, to open the pull request in a window: its text, its checks, the conversation and the diff. There, `Send` adds a comment (a line that you type after the bar is one too), and the tag has `Merge` and the other actions.

The same pull requests are files. [/mnt/github](/mnt/github/README) lists them all, and explains how to read, answer and merge one:

```sh
cd /mnt/github/cosmic-lua/use/pull
cat index
plumb 266/changes.diff
echo 'Good.' >> 266/said
```

Other people write these texts, so a button in one of these files shows only as its words.

## keys

The machine keeps your keys in an encrypted file. A program has only the name of a key, such as `key:api.openai.com`. When the program sends this name to that host, the key takes the place of the name.

[Keys](<!Keys>) lists the hosts that have a key. There you can add a key and delete one. Only you can delete a key: a program can only ask, and then you press the button. To replace a key, delete it and add the new one. In the page, while the window is open, a request that needs a missing key waits, and the window asks you for the key. In the apps such a request does not wait: type `Keys api.example.com` in a tag first, with the host that needs the key.

Programs also find the list as a file: `cat /mnt/factotum/ctl`.

An app can also show a field for a key in its own window. Click [Add a key for api.example.com](<!echo hidden api.example.com sk- Type a key of Example \> /mnt/acme/$FROMID/ctl>) to see how. A field for the key appears above this text. If you have no key, click [Remove the field](<!echo hidden \> /mnt/acme/$FROMID/ctl>). The line behind the first button is:

```sh
echo hidden api.example.com sk- Type a key of Example > /mnt/acme/$FROMID/ctl
```

It has the host, the start of a key, and the words in the field. `FROMID` is the id of the window where you clicked. A program then sends the header `authorization: Bearer key:api.example.com`.

## your own network

[Tailnet](<!Tailnet>) makes this page a machine of your [Tailscale](https://tailscale.com) network. Click `Join`, and approve the machine at the address that appears. The page joins again each time it loads, until you click `Leave`. With an [auth key](<!Keys controlplane.tailscale.com>) of Tailscale in the store of your keys, it joins without your approval, and so can any program here. `Tailnet --help` explains how to join with a key or at another server.

Programs also find the tailnet as files in `/net/tailnet`: `cat /net/tailnet/status` shows the state, and `ls /net/tailnet/peers` the machines.

`/net.alt/tcp` has the same network as files, as Plan 9 has it. `bind /net.alt/tcp /net/tcp` makes programs connect by these files, or by those of another network that you mounted. In `( )` with a command, only that command uses them: `(bind /net.alt/tcp /net/tcp; http_proxy= cosmic fetch http://NAME)`. The empty `http_proxy` is necessary, because requests go through the store of your keys if it is set, and the store connects by its own network. Requests by https do not use them, and `mount tcp://HOST:PORT` does not work after such a `bind`.

Programs and agents then reach your other machines by name, for example with `cosmic fetch http://NAME`. `cat /net/tailnet/peers/NAME` shows the way to one. If one of them is an exit node, programs can reach all sites through it.

## your computer

A program of your computer can serve files with [cosmic.service](/docs/cosmic.service.md). This page shows the ones that you name. Run this in a terminal there, and open the address that it prints:

```sh
cosmic machine --page 8100 --service notes
```

The files of the service `notes` are then in `/n/notes`, for the programs and agents here. In the app for the Mac, sign in to your computer as `Claude` says. After each start of the command, sign in again.

Two other values of `--service` give much more. With `--service /cmd`, this page can run any program of your computer, by `/n/cmd`. With `--service /net/unix`, it can connect to each Unix socket that you can connect to, by `/n/unix`. [A machine for the page](/docs/guides/page.md) describes this.

## services of another machine

Each folder in `/mnt` and `/n` with a `README` is a service, and a machine of your tailnet can use those of another one. So one machine can keep the [feedback](/mnt/bugs/README) or the conversations of all.

On the machine that has the service, offer it at a port. For a service of the machine itself, such as the earlier days at `/n/dump`, write the path `/dev/machine/dump` in place of the name. A page in a browser and the apps cannot offer a service, but `cosmic machine` can:

```sh
echo 'serve bugs 5642' > /net/tailnet/ctl
```

On the other machine, mount it. The folder then has the files of the first machine, for this shell and for what it starts:

```sh
mount tcp://mack:5642 /mnt/bugs
```

To do this at each start and for all programs of the page, write that line with `-l` in the script [~/namespace](/use/namespace): copy [/use/own/namespace](/use/own/namespace) and add the line. The page runs it at each start. With `-l`, the page does not wait for the other machine, which can also start later:

```sh
mount -l tcp://mack:5642 /mnt/bugs
```

If it mounts a folder of this page, such as `/mnt/bugs`, the page does not start its own service for that folder.

A window that you open from a shell has what `mount` and `bind` put there too. In parentheses, `mount` and `bind` count for that line alone. This opens an `Agent` window with the conversations, the keys and the Claude Code of your computer in place of those of this page:

```sh
(bind /n/agent /mnt/agent && Agent)
```

The window keeps this after the page loads again. Such an agent works with the files of your computer, and while the window is open, also with this page. An agent that you start with `Claude` works with this page alone.

Each machine that the policy of your tailnet lets through can do all that the files of the service allow. A service knows only the files of its own machine: if it points at a text, as the marks do, it cannot look into yours.

## lock your files

Type `Lock` in the tag at the top and press Enter. The first time, this only creates a passkey. Once your password manager has saved it, type `Lock` again: the page asks for the passkey, locks the files, and then asks for it each time it loads.

- **Without the passkey, nobody can open your files. There is no recovery.**
- If this browser already uses a passkey for the page, `Lock` uses the same one. If that passkey is gone and the files are not locked, `Lock new` creates another one.
- The first lock copies all files, so it needs as much free space as they take.
- Later, `Lock` ends all programs and locks the page again.
- In the apps for the Mac, the iPhone and the iPad, Touch ID, Face ID or the password of the device takes the place of the passkey, so the first `Lock` locks the files at once. Only that device can open the files: a backup on another Mac or a new iPhone does not help. Compiled copies of your programs, and the names of the commands and programs that ran, stay readable outside of the lock. Claude Code also keeps its own copies of your conversations with it in the home folder of a Mac. Your keys are in an encrypted file of their own, and its key is in the keychain of the device.

## speed

The page records how long its work takes, in the file `~/.cache/measures.db`. [Measure](<!Measure>) shows a report. If something is slow, ask an agent why: it can read the same records. To delete them, run `rm ~/.cache/measures.db` and load the page again.

## when something is wrong

[Info](<!Info>) shows the versions, your system, the disk, the connections and the last errors. It has no keys, only the names of their hosts, and it sends nothing. Read it, then copy it into your report.

You know the whole page now. Keep [all commands and keys](commands.md) for reference, and return to [the start](~/home.md) when you like.
