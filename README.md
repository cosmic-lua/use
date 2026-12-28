# use

The page at https://use.cosmic.as: a place to read, write and run things, in one browser tab. It shows windows of text in columns, in the
way of the editor Acme. The machine behind it is [cosmic](https://github.com/cosmic-lua/cosmic), compiled to WebAssembly, and its programs are in Teal.

- `static/` is the page. `app.js` draws the windows and reports what a person does. `worker.js` starts the machine. `github.js` signs in to GitHub.
  `tailnet.js` starts the node of a tailnet (`tailnet.tl`) beside the machine, and leads the connections of programs to it.
- `static/home/` has the files that a person finds in their home folder, among them all programs of the page: `apps/windows` holds the windows,
  and each other folder of `apps` is an app. `home.md` is the first text that a person sees. A person can change each file in the page.
- [`static/home/lib/host.tl`] names each message between the program of the windows and the page, for another host or a test.
- `mac/` is the same page as an app for the Mac, in Swift. It runs the machine as a normal program, and draws the windows itself.
- `static/home/tests/` has the tests of these programs. `tests/` has the tests that need a browser.
- `cmd/` has the programs of this repository. `cmd/dev` serves the page while you edit it. `cmd/site` makes what is published, with the pages of
  the documentation: `/docs`, `/errors`, `/guides` and `/help`. `cmd/deploy` publishes it. `cmd/sign_in` is the Worker that passes the sign-in to
  GitHub on, because a page cannot read the answers of github.com. It stores nothing. `site/` has the modules of these programs.
- `cmd/bridge/` lets the Claude Code or the Antigravity of a computer be the agent in a window (cmd/bridge/README.md).
- `icon/` has the drawings of the app's icon. `app.svg` has round corners, for [`static/cosmic-192.png`] and [`static/cosmic-512.png`]. `square.svg` is
  for [`static/cosmic-square-512.png`]: iPhone and Android cut the corners themselves. A browser tab shows [`static/cosmic.svg`], a simpler drawing
  for small sizes, or the PNG if it cannot read SVG.
  [`static/cosmic-glyph.svg`] is the icon in one color: that of the text around it if the SVG stands in the HTML itself, and black in an `<img>`. `glyph-small.svg` is the same without the sun, for less than 16 pixels.
- [`bin/cosmic`] is the cosmic that makes and runs all of this. The file `cosmic.pin` beside it names the release.

## Change it and look at it

```sh
bin/cosmic cmd/dev/main.tl
```

The page is then at http://localhost:8190. The first start makes the parts that the page needs from cosmic. After you save a file in `static/`, the
page shows the change. A stylesheet takes effect at once. An app, a view or a text in `static/home/` goes to the running page: a window that runs the
app by its name runs it again. Any other file loads the page again, such as a module in `lib/` or the app `windows`. The page also shows the faults of its Teal programs.

To change cosmic too, name the cosmic of a checkout. Build it once for all systems, because the page needs its WebAssembly core:

```sh
(cd ../cosmic && bin/zig build boot -Dboot-cores=all)
COSMIC_TOOL=../cosmic/bin/cosmic bin/cosmic cmd/dev/main.tl
```

A saved Teal file of cosmic then builds that cosmic, makes the parts again and loads the page. After a change of its C code or of
`js/core.js`, run `bin/zig build` as above.

The app for the Mac needs a Mac with Apple's command line tools. `bin/cosmic cmd/mac/main.tl make` makes it, and `check` in place of `make`
tests it, with Node for the stand-ins of its agents (`tests/data`):

```sh
bin/cosmic cmd/mac/main.tl make && open o/mac/cosmic.app
```

It keeps its files in `~/Library/Application Support/use`, and the keys of a person in the keychain. `Lock` encrypts its files with a key
that only Touch ID or the password of this Mac gives. It cannot sign in to GitHub yet.

## Check it

```sh
bin/cosmic check && bin/cosmic test cmd && bin/cosmic cmd/site/main.tl check
(cd static/home && COSMIC_TREE=. ../../bin/cosmic test tests)
```

`apps/windows` holds all state of the page and decides everything, so its tests need no browser. `tests/desk.tl` starts it and plays the page: it
sends the presses and lines of a person, and reads what the page would show. Most take one or two seconds. For an agent, `tests/model.tl` also plays
the model. Write a test in this way unless it is about the browser itself: the selection, focus, sizes, storage or keys at the network.

```sh
bin/cosmic cmd/site/main.tl make && bin/cosmic cmd/site/main.tl lay
node tests/run.mjs
```

The few tests of the browser need Node and the Playwright that [`tests/package.json`] names. `node tests/run.mjs NAME` runs one test.

## Publish it

`cmd/site/main.tl lay` also compiles the programs that each start runs ([`site/builds.tl`]), so that a browser does not have to. The page of `cmd/dev`
compiles them itself.

A push to `main` runs the workflow `site`. It runs the checks and the tests without a browser, and publishes the site if they pass. A pull
request also runs the browser tests. https://use.cosmic.as/commit.txt
names the commit that is published. A person who has the page open keeps the version that they have until they load the page again.

A commit message that says "cosmic PR N" means pull request N of cosmic.

[`bin/cosmic`]: bin/cosmic
[`site/builds.tl`]: site/builds.tl
[`static/cosmic-192.png`]: static/cosmic-192.png
[`static/cosmic-512.png`]: static/cosmic-512.png
[`static/cosmic-glyph.svg`]: static/cosmic-glyph.svg
[`static/cosmic-square-512.png`]: static/cosmic-square-512.png
[`static/cosmic.svg`]: static/cosmic.svg
[`static/home/lib/host.tl`]: static/home/lib/host.tl
[`tests/package.json`]: tests/package.json
