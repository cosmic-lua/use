--- Serves the pull requests of GitHub as files ([`cosmic.github.srv`]), at /mnt/github for all programs (lib/served.tl).

local GithubFiles = require("cosmic.github.srv")

assert(GithubFiles.run("github"))
