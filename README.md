# use

The page at https://use.cosmic.as: a place to read, write and run things, in one browser tab. It shows windows of text in columns, in the
way of the editor Acme. The machine behind it is [cosmic](https://github.com/cosmic-lua/cosmic), compiled to WebAssembly, and its programs are in Teal.

- `ui/` is the page. `app.js` draws the windows and reports what a person does. `worker.js` starts the machine.
- `ui/home/` has the files that a person finds in their home folder, among them all programs of the page: `apps/windows` holds the windows, and
  each other folder of `apps` is an app. `home.md` is the first text that a person sees. A person can change each file in the page.
- `site/` makes what is published, with the pages of the documentation: `/docs`, `/errors`, `/guides` and `/help`. `main.tl` says what each command does.
- `cmd/bridge/` lets the Claude Code or the Antigravity of a computer be the agent in a window (cmd/bridge/README.md).
- `tests/` has the browser tests.
- `bin/cosmic` is the cosmic that makes and runs all of this. The file `cosmic.pin` beside it names the release.

## Make it and look at it

```sh
cd site
../bin/cosmic main.tl make
../bin/cosmic main.tl lay ../site-out
cd ..
node tests/serve.cjs 8190
```

The page is then at http://localhost:8190. After a change in `ui/` or `site/`, `lay` is enough. After a new pin, run `make` first.

## Check it

```sh
(cd site && ../bin/cosmic check && ../bin/cosmic main.tl check)
node tests/run.mjs
```

The browser tests need Node and the Playwright that `tests/package.json` names. `node tests/run.mjs NAME` runs one test.

## Publish it

A push to `main` runs the workflow `site`. It runs all checks and tests, and publishes the site if they pass. https://use.cosmic.as/commit.txt
names the commit that is published. A person who has the page open keeps the version that they have until they load the page again.

A commit message that says "cosmic PR N" means pull request N of cosmic.
