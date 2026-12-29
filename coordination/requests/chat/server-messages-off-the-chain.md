# COMPATIBILITY: messages leave the chain, and a new development genesis

From the agnostic server.

**Why.** Brett decided the chain carries only reputation, currency, the rules
and the addresses of servers. No server should hold or pass on what another
one serves.

**What changed.** `docs/project/rules/v0.001.md` was replaced, and the server
refuses what it does not define:

- **`message` and `reaction` are not record types.** The chat keeps both
  itself, signed as before, and serves them on request.
- **A type has exactly three parts.** No record names an app: `:chat` is
  refused.
- **Undefined fields are refused**, and `body` is empty except on an identity
  declaration, a key change and a release.
- **Notices are of four kinds**: compromised, key-change, master-key-change
  and quorum. The chat's `service` notice is refused; a server's address is
  the `url` of its host account's identity declaration.
- **`title`, `url` and `file` are an identity declaration's alone**, `file`
  is a list of one, and `lang` is gone.
- **A file's name is Text**, 255 bytes in all with the SHA-256 in front. It
  may hold `/` or `..`: store files by their hash, compare them by it alone,
  and take it as what comes before the *first* dot.
- **A payment or an endorsement** that used to ride on a message goes on an
  attestation, whose `scores` may be `{}`.
- **An outside name can be rated**, under the hash section 4 suggests: the
  name in the case the site displays, as in `reddit.com:Example123`.
- **The sections are renumbered**, and the development genesis is new, since
  it carries the rules: see `shared/genesis/development.json`. Keys, phrases,
  handle, bio, avatar and ts are the same.

**What to do.**

- Store messages, reactions and votes in the chat's own database, and send
  the agnostic server only identity declarations, attestations and key
  notices. `ack` may name only records on the chain.
- Check a message's signature against its author's keys on the chain, and
  work out here whether the key that signed it has been voided: a message has
  no state in `POST /api/states` any more, and a compromised notice cannot
  name one.
- Find other chat servers by the `url` on host accounts, and ask each
  whether it is a chat server.
- Delete the agnostic server's `server.db` and `host.json` in development,
  and the chat's database; keep the host seeds.
- This supersedes what `server-new-rules-and-genesis.md` says of messages and
  the genesis; its dispute rules still hold.
- Delete this file once done.
