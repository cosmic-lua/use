# use

The page at https://use.cosmic.as: a place to read, write and run things, in one browser tab. It shows windows of text in columns, in the
way of the editor Acme. The machine behind it is [cosmic](https://github.com/cosmic-lua/cosmic), compiled to WebAssembly, and its programs are in Teal.

- `static/` is the page. `app.js` draws the windows and reports what a person does. `worker.js` starts the machine.
- `static/home/` has the files that a person finds in their home folder, among them all programs of the page: `apps/windows` holds the windows,
  and each other folder of `apps` is an app. `home.md` is the first text that a person sees. A person can change each file in the page.
- `cmd/` has the programs of this repository. `cmd/dev` serves the page while you edit it. `cmd/site` makes what is published, with the pages of
  the documentation: `/docs`, `/errors`, `/guides` and `/help`. `cmd/deploy` publishes it. `site/` has the modules that they share.
- `tests/` has the browser tests.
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

## Check it

```sh
bin/cosmic check && bin/cosmic cmd/site/main.tl check
bin/cosmic cmd/site/main.tl make && bin/cosmic cmd/site/main.tl lay
node tests/run.mjs
```

The browser tests need Node and the Playwright that [`tests/package.json`] names. `node tests/run.mjs NAME` runs one test.

## Publish it

A push to `main` runs the workflow `site`. It runs all checks and tests, and publishes the site if they pass. https://use.cosmic.as/commit.txt
names the commit that is published. A person who has the page open keeps the version that they have until they load the page again.

A commit message that says "cosmic PR N" means pull request N of cosmic.

[`bin/cosmic`]: bin/cosmic
[`tests/package.json`]: tests/package.json
