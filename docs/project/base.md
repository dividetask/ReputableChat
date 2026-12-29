# Reputation base

**Status: draft.** Until it is adopted, [rules/v0.001.md](rules/v0.001.md) is the rules, and where the two differ that file is right.

This is the layer every Reputation app shares: a chain of signed records that carries four things and no content.

- **Reputation**: accounts, and the ratings they give each other.
- **Currency**: tokens an account issues, and who holds them.
- **Rules**: this document and its later versions.
- **Addresses**: where servers can be reached.

Messages, listings, files and everything else an app handles stay on the server that serves them.

**Nothing on the chain is private.** Every record is public and permanent. As with Bitcoin, privacy comes only from obscurity: anyone may have as many accounts as they like, and using disposable ones makes tracking a person expensive, not impossible.

A guideline is advice; everything else here is enforced.

## 1. Values

- **Text**: UTF-8, no whitespace at either end, and no control characters but tab, newline and carriage return. Limits are in bytes.
- **Decimal**: a number as a string with exactly one spelling: an optional minus sign, a whole part with no leading zeros, and optionally a point and 1 to 18 digits, the last not zero. `"0.5"`, never `".5"` or `"0.50"`; `"0"`, never `"-0"`.
- **Timestamp**: an integer, whole seconds since 1970-01-01 00:00 UTC.
- **Record hash**: 64 lowercase hex characters (section 2). A list of them is sorted, with no duplicates.
- **Key**: an Ed25519 public key, 32 bytes in base64url. Base64url is always without padding.
- **File**: the SHA-256 of a file's bytes in lowercase hex, a dot, and a name, which is Text. At least 1 byte of name, and at most 255 bytes in all. Only this form is checked, not the file, and the name is never safe to use as a path.

## 2. Records

A record is a payload and a signature over it.

- **Payload**: a JSON object in canonical form: keys sorted, no whitespace, UTF-8, no floating-point numbers.
- **Signature**: Ed25519 over the payload's bytes, by the key in its `pubkey` or `mpubkey`, 64 bytes in base64url. If it carries both, either may verify.
- **Record hash**: the SHA-256 of the payload, a newline and the signature. It is the record's identity.
- **History**: the records its `ack` names, and theirs, back to the genesis record. It never includes the record itself, and is fixed at signing.

**Validity is decided by the record and its history, and nothing else.** No later record can make an earlier one invalid. An invalid record is refused, and no record may acknowledge it. Any record may acknowledge a valid one, within the limits below.

The **genesis record** is the developer's first identity declaration. Every history leads back to it.

**Content signed off the chain.** An app may sign a message with an account's key in the same form. It is not a record: its `type` names no record type in section 4, no record acknowledges or names it, and the chain says only whose key signed it.

## 3. Fields

Every record carries these:

| field | holds | rule |
|---|---|---|
| `type` | Text | `reputablechat:<record type>:<rules version>` and nothing further, the record type being one in section 4. The version is 1 to 32 lowercase letters, digits, dots and hyphens. |
| `id` | record hash | The account ID: the hash of the account's first identity declaration, which alone omits it. |
| `pubkey`, `mpubkey` | keys | The working key and the master key. A record carries the one it is signed with and may carry both; a first declaration always carries `pubkey`. |
| `ack` | record hashes | The newest records the author has seen and chooses to acknowledge: at most 16, or on a heartbeat as many as fit in 1,048,576 canonical bytes. Empty only on the genesis record. |
| `ts` | timestamp | When the author says they signed; checked only between heartbeats. |
| `body` | Text, at most 16,000 bytes | Empty, except where section 4 or 5 gives it a use. |

Any record may also carry `endorse`: at most 256 record hashes, each in its history, that the author accepts. Any record but a heartbeat may carry `transfer`, which moves currency (section 6). Every other field belongs to the record types below that name it. A record with any other field is invalid.

## 4. Record types

- **`identity`** declares an account. A first declaration sets its keys and may be signed with either. A later one replaces the one before it, except for `adjudicators`. The genesis record also carries `rules` (section 8). All of these are optional:
  - `title`, the handle: Text of 1 to 64 bytes, not unique;
  - `body`, the bio;
  - `file`, the avatar: a list of one File;
  - `url`, the address other servers reach this one at: Text of 1 to 2,048 bytes with no whitespace, not checked to be a URL. A later declaration without it withdraws the address, though the earlier record stays on the chain;
  - `epubkey`, the encryption key others use to send this account private messages: an X25519 public key, 32 bytes in base64url. The chain does not use it. A later declaration without it withdraws it;
  - `adjudicators`: at most 16 account IDs, in the author's order, with no duplicates (section 5).
- **`attestation`** rates accounts. It requires `scores`, a map of account ID to `reputation`, the author's rating of that account's messages, and `trust`, the author's rating of its ratings. Both are decimals from -1 to 1. Whether an account ID names a real declaration is not checked, so a rating may also be of an outside name (below). It may carry `derived`, the same for accounts further away, calculated by any method. The two together are at most 1,048,576 canonical bytes. Guideline: an entry stands until a later attestation names that account again.
  **Rating an outside name.** Someone with no account is rated under the SHA-256, in lowercase hex, of `<site>:<name>` in UTF-8. The site is its domain in lowercase, without `www.`. The name is as the site writes it, without prefixes such as `u/` or `@`, in Unicode form NFC, and in lowercase if the site ignores case. So Reddit's u/Example123 is `reddit.com:example123`, rated under `826f58069b2c20a2eb9194bedd9680d3728e1242edb7276f3a604622a9d23de5`. The chain checks only that the key is 64 hex digits, so a name written any other way is a different subject. Nobody can sign as an outside name or claim one, and hashing it does not hide it. Guideline: its `trust` is 0.
- **`notice`** changes an account's keys or settles its disputes. It requires `kind`, one of the four in section 5.
- **`heartbeat`** joins branches (section 7).
- **`release`** changes the rules (section 8).

## 5. Keys and disputes

**Changing a key.** The notice's `body` is the new key and nothing else.

- `key-change` moves the working key. It is signed with one of the account's current keys.
- `master-key-change` moves the master key. It is signed with the current master key.

An account's **current** keys are the newest working key and the newest master key, tentative or not. A change takes effect at once but is **tentative** until confirmed. As seen by a record, an account's keys are those its first declaration set, each replaced by the latest change in the record's history. A record must be signed with one of the account's last confirmed keys, or the key of any tentative change, superseded ones included.

**Conflicts.** Two records are concurrent when neither is in the other's history. These conflict:

- two concurrent changes of the same key of one account;
- a key change, and a record signed with a key it superseded that has the change in its history;
- a `compromised` notice, and each record it names. The notice says those records are not the account holder's. It requires `target`, at most 256 record hashes, naming records of one account, and is signed with any key that account may still sign with, or by one of its adjudicators;
- two concurrent spends of the same output, or two concurrent records of an issuer that each endorse a different spend of the same output of its currency (section 6).

**Disputed.** A record *relies on* another when it would not be valid without it; acknowledging is not relying. As seen by a record, a record is disputed when it conflicts with another in that history and neither is confirmed or void, or when it relies on a disputed record. An account is disputed while any of its records is.

**Adjudicators** settle an account's disputes. A first declaration's list is in force at once; an absent or empty one names the developer's account alone. A later declaration without the field changes nothing, and one with an empty list proposes the developer's account. A new list takes effect when a majority of the list in force endorse the declaration carrying it or, while the account is not disputed, when a majority of them have each published 16 records with it in their history. An adjudicator endorses a record by naming it in the `endorse` of any record it signs. Guideline: before endorsing a contested key change, it verifies that the account's owner made it.

**Quorum.** A `quorum` notice confirms the records in its `target`, at most 256 record hashes, and names in `endorse` the endorsements it counts. It is valid when all of these hold:

1. Each record it names is a record of the one account or a compromised notice about it. None is void, no two conflict, and at least one is not yet confirmed.
2. Each is endorsed by more than half of the account's adjudicators as seen by the quorum, leaving out of the count any adjudicator that endorsed more than one of that record and those conflicting with it.
3. If the account's disputed records include a key change signed with the master key, or a record signed with a key such a change replaced, each record it names is signed with the master key or with a key that a master-signed key change introduced. The keys of the first declaration do not count as introduced. A compromised notice signed by an adjudicator is exempt, unless it names a record that itself meets this condition.
4. The account posts it, signed with a key it does not void or make obsolete. Otherwise, an account with a record relying on one it settles posts it, once its history holds six heartbeats of a single author that each hold every endorsement it counts.

**Outcome.** A quorum **confirms** the records it names and every record of the account they rely on. A disputed record that conflicts with a confirmed one is **void**, and so is any record that relies on a void one. Nothing else changes, and a dispute stays open until it is settled. Two spends of one output are settled by the currency's issuer instead: a quorum can confirm neither until the issuer has chosen. A void record stays on the chain and does nothing. When a key change is confirmed, every earlier key of that kind is obsolete: not void, but no longer able to sign.

## 6. Currency

Any account may be a currency, named by its account ID and issued by that account. What it is worth is the issuer's business; the chain records only who holds it. An account becomes a currency with an identity declaration, first or later, that issues some.

A `transfer` holds:

- `currency`: the account ID of the currency moved;
- `in`: the outputs it spends, 1 to 256, each named by the hash of the record that made it;
- `out`: the outputs it makes, 1 to 256, each holding `value`, a decimal above zero, and `to`, an account ID. Sorted by `to`, with no two to the same account.

An **output** belongs to its `to` and is spent whole, by a record of that account; change goes back as a new output.

- **Moving** carries all three, and the values in `out` add up to exactly those spent.
- **Issuing** carries `out` alone and makes the author's own currency, without limit.
- **Destroying** carries `currency` and `in`, and destroys everything it spends.

A record with a transfer is invalid if, as it sees the chain, the currency is not one; a `to` other than the author is not an account; or an output it spends is missing, belongs to another account, is of another currency, or is already spent. An issuing declaration makes its own account a currency.

**Double spends.** So an output can be spent twice only by concurrent records. Both are valid and disputed until the issuer endorses one, in any record it signs: that one is confirmed and the other void. The issuer chooses for its own double spends too, but only while its account is not disputed as seen by the endorsing record. A record is invalid if it endorses both spends, or endorses one when its history already holds the issuer's choice of the other. An output made by a void record does not exist, and a spend of it is void.

## 7. Heartbeats

A heartbeat acknowledges many records at once, so branches rejoin. Anyone may publish them. Beyond the required fields and its signing key it may carry `endorse` and nothing else, and its `body` is empty.

- It directly acknowledges its author's previous heartbeat, unless that one is of an earlier rules version.
- Its `ts` is at least 480 seconds after that of its author's previous heartbeat.
- It **orphans** a record that is not in its history when it comes 256 or more of its author's heartbeats after the newest of them in that record's history, or after the author's first if there is none. Both stay valid, but a record whose history holds both is invalid.

Guideline: servers refuse records whose `ts` is far from their own clock.

## 8. New versions

A release starts a new version of the rules, carried in its `rules`: Text of 1 to 64,000 bytes, a complete rules document. Its `body` may say what changed. Only releases and the genesis record carry `rules`. Every record it acknowledges is of the previous version, and every record that acknowledges it is of its own. Otherwise a record acknowledges only records of its own version. A record must conform to the newest rules it acknowledges.
