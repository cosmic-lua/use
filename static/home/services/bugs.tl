--- Serves the record of faults and ideas as files, for /mnt/bugs (lib/bugs.tl). It listens at the socket of the service `bugs`, which is /srv/bugs in the
--- page and in the apps.

assert(require("lib.bugs").run())
