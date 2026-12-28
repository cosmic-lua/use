--- The names that a terminal of the desktop runs something by. The program behind the page has no shell, so they are written out here, and
--- node/shell_commands_test.tl holds them to what cosmic says of itself.

local record ShellCommands
  --- The verbs of cosmic.
  VERBS: {string: boolean}
end

local function set(words: string): {string: boolean}
  local made: mut {string: boolean} = {}
  for word in words:gmatch("%S+") do
    made[word] = true
  end
  return made
end

ShellCommands.VERBS = set("repl sh sandbox machine agent test check fix build lsp sql json codec archive fetch time qr image git profile acme " ..
    "tailscale wireguard mcp compile docs uses todos help pack bom release cache ")

--- The shell's own commands, and the words that begin more than one.
local OWN <const> = ". : [ alias arch awk base32 base64 basename bg break builtin bunzip2 bzcat bzip2 cal cat cd chgrp chmod chown " ..
  "cksum clear cmp column comm command continue cp cut date dd diff dirname du echo egrep env eval exit expand " ..
  "export expr false fg fgrep file find fold free getopts grep groups gunzip gzip hash hd head help hexdump " ..
  "history hostname id install jobs join kill less let ln local ls md5sum mkdir mkfifo mktemp more mv nl nohup " ..
  "nproc od paste patch printenv printf ps pwd read readlink readonly realpath reset return rev rm rmdir sed seq " ..
  "set sh sha1sum sha256sum sha384sum sha3sum sha512sum shift shuf sleep sort source split stat strings sync tac " ..
  "tail tar tee test time timeout times touch tr trap tree true truncate tty type ulimit umask unalias uname " ..
  "unexpand uniq unlink unset unxz unzip unzstd uptime usleep wait watch wc wget which whoami xargs xxd xz xzcat " ..
  "yes zcat zip zstd zstdcat " ..
  "help if then else elif fi for while until do done case esac select function time in "

--- The names of a shell in a page that runs `programs` too, a space between two.
function ShellCommands.names(programs: string): {string: boolean}
  return set(OWN .. programs)
end

return ShellCommands
