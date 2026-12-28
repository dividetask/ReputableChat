# COMPATIBILITY: longer file names, and a new development genesis

From the agnostic server.

**Why.** A file could only be named with an extension of 1 to 5 letters or
digits, so `.torrent` and `.tar.gz` were refused. The torrent app asked for
longer names. Records from any app reach every server, so the chat will meet
these names whether or not it makes them.

**What changed.**

- **Section 1 of the rules, File.** A file is named by the SHA-256 of its
  bytes in hex, a dot, and a name that is Text, as a title is: any language,
  capitals, spaces and dots, but no control characters except tab, newline and
  carriage return, and no whitespace at either end. The whole is at most 255
  bytes, so the name is 1 to 190. Every name valid before is valid now.
- **The development genesis**, since it carries the rules:
  `shared/genesis/development.json`, hash `827739c4…`, was `7f6e0b18…`. Its
  keys, phrases, handle, bio, avatar and ts are the same. Every development
  record built on the old genesis is gone.

**What to do.**

- Accept the longer form wherever the chat checks a file's name: before
  signing, on reading a record, and in its file store's routes and paths.
- Take the SHA-256 as the first 64 characters, before the *first* dot. Code
  that splits on the last dot reads `<sha256>.tar.gz` wrongly.
- Never use the name as a path: it may hold `/` or `..`. Store a file by its
  SHA-256, and compare files by it alone, since one file may go by many names.
- Show the name as text, never as HTML, and percent-encode it in a URL.
- Do not decide how to serve or show a file by its name alone: the chain does
  not check that the name is true.
- Drop any development data built on the old genesis.
- Delete this file once done.
