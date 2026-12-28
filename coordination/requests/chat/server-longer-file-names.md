# COMPATIBILITY: longer file names, and a new development genesis

From the agnostic server.

**Why.** A file could only be named with an extension of 1 to 5 letters or
digits, so `.torrent` and `.tar.gz` were refused. The torrent app asked for
longer names. Records from any app reach every server, so the chat will meet
these names whether or not it makes them.

**What changed.**

- **Section 1 of the rules, File.** A file is named by the SHA-256 of its
  bytes in hex, a dot, and a name of lowercase letters, digits, dots, hyphens
  and underscores, with any number of dots; the whole at most 128 bytes, so
  the name is 1 to 63. As a pattern:
  `^[0-9a-f]{64}\.[a-z0-9._-]{1,63}$`. Every name valid before is valid now.
- **The development genesis**, since it carries the rules:
  `shared/genesis/development.json`, hash `c830d338…`, was `7f6e0b18…`. Its
  keys, phrases, handle, bio, avatar and ts are the same. Every development
  record built on the old genesis is gone.

**What to do.**

- Accept the longer form wherever the chat checks a file's name: before
  signing, on reading a record, and in its file store's routes and paths.
- Take the SHA-256 as the first 64 characters, before the *first* dot. Code
  that splits on the last dot reads `<sha256>.tar.gz` wrongly.
- Do not decide how to serve or show a file by its name alone: the chain does
  not check that the name is true.
- Drop any development data built on the old genesis.
- Delete this file once done.
