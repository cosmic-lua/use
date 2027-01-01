--- Serves the pull requests of GitHub as files ([`lib.github_files`]), at /mnt/github for all programs (lib/served.tl).

local GithubFiles = require("lib.github_files")

assert(GithubFiles.run("github"))
