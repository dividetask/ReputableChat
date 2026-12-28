# Reputation base

**Status: draft.** Until it is adopted, [rules/v0.001.md](rules/v0.001.md) is the rules, and where the two differ that file is right.

This is the layer every Reputation app shares: what a record is, who signed it, and whether it is valid. What an app shows, stores or sends is for that app's own document. A guideline is advice; everything else here is enforced.

## 1. Values

- **Text**: UTF-8, no whitespace at either end, and no control characters but tab, newline and carriage return. Limits are in bytes.
- **Decimal**: a number as a string with exactly one spelling: an optional minus sign, a whole part with no leading zeros, and optionally a point and 1 to 18 digits, the last not zero. `"0.5"`, never `".5"` or `"0.50"`; `"0"`, never `"-0"`.
- **Timestamp**: an integer, whole seconds since 1970-01-01 00:00 UTC.
- **Record hash**: 64 lowercase hex characters (section 2). A list of them is sorted, with no duplicates.
- **Key**: an Ed25519 public key, 32 bytes in base64url. Base64url is always without padding.
- **File**: the SHA-256 of a file's bytes in lowercase hex, a dot, and an extension of 1 to 5 lowercase letters or digits. Only this form is checked, not the file.

## 2. Records

A record is a payload and a signature over it.

- **Payload**: a JSON object in canonical form: keys sorted, no whitespace, UTF-8, no floating-point numbers.
- **Signature**: Ed25519 over the payload's bytes, by the key in its `pubkey` or `mpubkey`, 64 bytes in base64url. If it carries both, either may verify.
- **Record hash**: the SHA-256 of the payload, a newline and the signature. It is the record's identity.
- **History**: the records its `ack` names, and theirs, back to the genesis record. It never includes the record itself, and is fixed at signing.

**Validity is decided by the record and its history, and nothing else.** No later record can make an earlier one invalid. An invalid record is refused, and no record may acknowledge it. Any record may acknowledge a valid one, within the limits below.

The **genesis record** is the developer's first identity declaration. Every history leads back to it.

## 3. Fields

| field | holds | rule |
|---|---|---|
| `type` | Text, at most 128 bytes | Required. `reputablechat:<record type>:<rules version>`, the record type being one in section 4, then any further parts, which the chain ignores and an app may use to name itself. Each part after the first is 1 to 32 lowercase letters, digits, dots and hyphens. |
| `id` | record hash | Required, except on an account's first identity declaration, whose hash it is. The account ID. |
| `pubkey` | key | The working key. Required on a first identity declaration and on any record signed with it. |
| `mpubkey` | key | The master key. Required on any record signed with it. |
| `ack` | record hashes | Required. The newest records the author has seen and chooses to acknowledge: at most 16, or on a heartbeat as many as fit in 1,048,576 canonical bytes. Empty only on the genesis record. |
| `ts` | timestamp | Required. When the author says they signed; checked only between heartbeats. |
| `body` | Text, at most 16,000 bytes | Required; may be empty. |
| `title` | Text, 1 to 280 bytes | Optional. |
| `target` | at most 256 record hashes | Optional. The records this one is about. |
| `endorse` | at most 256 record hashes | Optional. Records the author accepts, each in this record's history. |
| `file` | at most 16 Files | Optional. In the author's order, with no duplicates. |
| `url` | Text, 1 to 2,048 bytes | Optional. No whitespace; not checked to be a URL. |
| `rules` | Text, 1 to 64,000 bytes | A complete rules document. Required on the genesis record and on releases; allowed nowhere else. |

Every record carries `pubkey`, `mpubkey` or both. This document gives no meaning to a field it does not define.

## 4. Record types

- **`identity`** declares an account. A first declaration sets its keys and may be signed with either. A later one replaces the one before it, except for `adjudicators`. It may carry:
  - `title`, the handle: at most 64 bytes, and not unique;
  - `body`, the bio;
  - `file`, whose first entry is the avatar;
  - `adjudicators`: at most 16 account IDs, in the author's order, with no duplicates (section 5).
- **`attestation`** rates accounts. It requires `scores`, a map of account ID to `reputation`, the author's rating of that account's messages, and `trust`, the author's rating of its ratings. Both are decimals from -1 to 1. Whether an account ID names a real declaration is not checked. It may carry `derived`, the same for accounts further away, calculated by any method. The two together are at most 1,048,576 canonical bytes. Guideline: an entry stands until a later attestation names that account again.
- **`message`** has no meaning to the chain beyond its fields.
- **`reaction`** requires `target`, the records it reacts to, of any type.
- **`notice`** requires `kind`, Text of 1 to 64 bytes. Section 5 defines four kinds. The chain accepts any other and ignores it.
- **`heartbeat`** joins branches (section 6).
- **`release`** changes the rules (section 7).

## 5. Keys and disputes

**Changing a key.** The notice's `body` is the new key and nothing else.

- `key-change` moves the working key. It is signed with one of the account's current keys.
- `master-key-change` moves the master key. It is signed with the current master key.

A change takes effect at once but is **tentative** until confirmed. As seen by a record, an account's keys are those its first declaration set, each replaced by the latest change in the record's history. A record must be signed with one of the account's last confirmed keys, or the key of any tentative change, superseded ones included.

**Conflicts.** Two records are concurrent when neither is in the other's history. These conflict:

- two concurrent changes of the same key of one account;
- a key change, and a record signed with a key it superseded that has the change in its history;
- a `compromised` notice, and each record it names. The notice says those records are not the account holder's. It requires `target`, naming records of one account, and is signed with one of that account's current keys or by one of its adjudicators.

**Disputed.** A record *relies on* another when it would not be valid without it; acknowledging is not relying. As seen by a record, a record is disputed when it conflicts with another in that history and neither is confirmed or void, or when it relies on a disputed record. An account is disputed while any of its records is.

**Adjudicators** settle an account's disputes. An absent or empty list names the developer's account alone. A new list takes effect when a majority of the list in force endorse the declaration carrying it or, while the account is not disputed, when a majority of them have each published 16 records with it in their history. An adjudicator endorses a record by naming it in the `endorse` of any record it signs. Guideline: before endorsing a contested key change, it verifies that the account's owner made it.

**Quorum.** A `quorum` notice confirms the records in its `target`, and names in `endorse` the endorsements it counts. It is valid when all of these hold:

1. Each record it names is a record of the one account or a compromised notice about it. None is void, no two conflict, and at least one is not yet confirmed.
2. Each is endorsed by more than half of the account's adjudicators as seen by the quorum, leaving out of the count any adjudicator that endorsed more than one of that record and those conflicting with it.
3. If the account's disputed records include a key change signed with the master key, or a record signed with a key such a change replaced, each record it names is signed with the master key or with a key that a master-signed key change introduced. The keys of the first declaration do not count as introduced.
4. The account posts it, signed with a key it does not void or make obsolete. Otherwise, an account with a record relying on one it settles posts it, once its history holds six heartbeats of a single author that each hold every endorsement it counts.

**Outcome.** A quorum **confirms** the records it names and every record of the account they rely on. A disputed record that conflicts with a confirmed one is **void**, and so is any record that relies on a void one. Nothing else changes, and a dispute no quorum settles stays open. A void record stays on the chain and does nothing. When a key change is confirmed, every earlier key of that kind is obsolete: not void, but no longer able to sign.

## 6. Heartbeats

A heartbeat acknowledges many records at once, so branches rejoin. Anyone may publish them. Beyond the required fields and its signing key it may carry `endorse` and nothing else, and its `body` is empty.

- It directly acknowledges its author's previous heartbeat, unless that one is of an earlier rules version.
- Its `ts` is at least 480 seconds after that of its author's previous heartbeat.
- It **orphans** a record that is not in its history when it comes 256 or more of its author's heartbeats after the newest of them in that record's history, or after the author's first if there is none. Both stay valid, but a record whose history holds both is invalid.

Guideline: servers refuse records whose `ts` is far from their own clock.

## 7. New versions

A release starts a new version of the rules, carried in its `rules`; its `body` may say what changed. Every record it acknowledges is of the previous version, and every record that acknowledges it is of its own. Otherwise a record acknowledges only records of its own version. A record must conform to the newest rules it acknowledges.
