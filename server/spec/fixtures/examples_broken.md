# Records that break a rule, signed correctly

Appended to the example chain by spec/examples_spec.rb, which asserts that the
checker rejects every one of them. Signed with the real example keys, so the
signature and hash checks pass and the rule checks are what has to catch them.
A checker that quietly stopped looking would pass this file, and the spec would
then fail rather than going green on nothing.

## early

A heartbeat 60 seconds after its author's previous one, where the rules set a floor of 480.

Signed with: server.

```
payload:   {"ack":["f3eaf61d446a4e29604cf8f0f7981561a17d21a6c89a7f69784c9fd4bff07ba8"],"body":"","id":"5b212b850588125b7e7632c6e6a86da6671be9cf73b3303d3a3ca8aa73576e63","pubkey":"kGG17NiNWujZki2cS5D2SAm5B4AYvbNxB1DlAbWY9dU","ts":1790202880,"type":"reputablechat:heartbeat:v0.001"}
signature: msk1xQcFBtQevieRvirGVkZH_-_TJ783YI54D8rO-TJMVcdlNT18tUCZFN26ikU5EmiquYUco1Xl2YVD5gJ0Cg
hash:      5313b1ddeb53e4624b5bcc759c0d9696d87bd1d7eb2d1dd2148def02a53807e5
```

## unsorted

A record whose ack is in descending order, where the rules require it sorted.

Signed with: alice-recovered.

```
payload:   {"ack":["8f37c29219c5f731529d9bce9a21411cb55fdbb32a6850f91a0d2f442ddf3fab","46072ae09a8e11cea60d8081b5305089312aba5b4b7336d8c2c5870876ccab7d","342dea3dbb0e6aa23a3f69a51a90f111ad7f7e085c0aa6d081046a5579ec819b"],"body":"","id":"64b050b3d5a2025b44687d3baff2d67a5ba634c3251f8b92bc421efff71ee71c","pubkey":"s4QVXvEpTj_ZBxXLun1A-tCxqIDhRvU1URnZZRHnYLE","scores":{},"ts":1790203300,"type":"reputablechat:attestation:v0.001"}
signature: rzvqX4dwvXdovDoNooAxVXP_17hpAL5hO-CQWYq-Tr9t7AXaa2mlJJT9wtJjk1fXNtPjxy0ag3tKVcOAu4_lBA
hash:      4fdce792067fce022faab12df2091470d2ee361845e25caf032db69f3ffe5828
```

## unbalanced

A transfer that spends 99 and makes 98, where the rules require them to add up.

Signed with: alice-recovered.

```
payload:   {"ack":["342dea3dbb0e6aa23a3f69a51a90f111ad7f7e085c0aa6d081046a5579ec819b"],"body":"","id":"64b050b3d5a2025b44687d3baff2d67a5ba634c3251f8b92bc421efff71ee71c","pubkey":"s4QVXvEpTj_ZBxXLun1A-tCxqIDhRvU1URnZZRHnYLE","scores":{},"transfer":{"currency":"5ded32bc5d0c4f6f46c7746988ce65e1afa5621f701915d678e7240cef143744","in":["b852d06bdea9bd23cb397120f787729e20219dcdc9a0d806af709a1b1024bbef"],"out":[{"to":"64b050b3d5a2025b44687d3baff2d67a5ba634c3251f8b92bc421efff71ee71c","value":"98"}]},"ts":1790203360,"type":"reputablechat:attestation:v0.001"}
signature: DA4CEoM0dfyuafwOsTObikfjT5WBbPiSgUPo4yATznbutkHojESAZnEqbxw6bPfE3vrV2yWMCANKaJxJFZu_AA
hash:      66969c5451a2237f9fcbcb910ea16cbc604afd9385ed507f1bb82ca52831acb5
```

## overlong-file

An avatar whose file is 256 bytes, one over the limit.

Signed with: alice-recovered.

```
payload:   {"ack":["342dea3dbb0e6aa23a3f69a51a90f111ad7f7e085c0aa6d081046a5579ec819b"],"body":"","file":["aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"],"id":"64b050b3d5a2025b44687d3baff2d67a5ba634c3251f8b92bc421efff71ee71c","pubkey":"s4QVXvEpTj_ZBxXLun1A-tCxqIDhRvU1URnZZRHnYLE","title":"Alice","ts":1790203300,"type":"reputablechat:identity:v0.001"}
signature: fgeMpPFMDB5r3RKU1TGY1YwyLAdDj92MylR5uu-aBu99N2vn_53oNqjQThoMxf5P1AVRWUDa1solKj3dvzAeCw
hash:      9ee965fd9f9895be03f8eb28f91ba0a96462bcf2da9c38c7c39a1b45fa8c2c32
```

## file-control-character

An avatar whose file name holds a control character, which Text may not.

Signed with: alice-recovered.

```
payload:   {"ack":["342dea3dbb0e6aa23a3f69a51a90f111ad7f7e085c0aa6d081046a5579ec819b"],"body":"","file":["aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.bell\u0007.png"],"id":"64b050b3d5a2025b44687d3baff2d67a5ba634c3251f8b92bc421efff71ee71c","pubkey":"s4QVXvEpTj_ZBxXLun1A-tCxqIDhRvU1URnZZRHnYLE","title":"Alice","ts":1790203300,"type":"reputablechat:identity:v0.001"}
signature: 7GIe_sh123KgfQ2_pOluht7DhVa6okhD1Ga1trbKSf1ialH0nHSQ5k5lpQqrteF9D2NScJzrpgSQo3QkDdGXBw
hash:      cbf240f5ac813d460a98a96008eb78e039e714246133c900113f8956e4d34e14
```

## message

A chat message, signed in the form of a record. Messages stay with the server that serves them, and `message` is no record type.

Signed with: alice-recovered.

```
payload:   {"ack":["342dea3dbb0e6aa23a3f69a51a90f111ad7f7e085c0aa6d081046a5579ec819b"],"body":"Hello.","id":"64b050b3d5a2025b44687d3baff2d67a5ba634c3251f8b92bc421efff71ee71c","pubkey":"s4QVXvEpTj_ZBxXLun1A-tCxqIDhRvU1URnZZRHnYLE","ts":1790203300,"type":"reputablechat:message:v0.001"}
signature: klVYy_uYSE_pJPFURqdl3X7W0E6d5zWaD1drpcAkJOPQbHQU0EWA06jxzPWV_SovpABUklJSGopF2QSZRGChCw
hash:      dd9e621ff664a8959610ade10ed0bc696d4df0fec1776c43ec37bcd005693621
```

## app-label

A rating whose type names the app it came from.

Signed with: alice-recovered.

```
payload:   {"ack":["342dea3dbb0e6aa23a3f69a51a90f111ad7f7e085c0aa6d081046a5579ec819b"],"body":"","id":"64b050b3d5a2025b44687d3baff2d67a5ba634c3251f8b92bc421efff71ee71c","pubkey":"s4QVXvEpTj_ZBxXLun1A-tCxqIDhRvU1URnZZRHnYLE","scores":{},"ts":1790203300,"type":"reputablechat:attestation:v0.001:chat"}
signature: YFoHJQ9uXlzRBavQoTueI82Sn4aEJ-IfV5LCEUHe0iGT320xoJ7eZQhA7nyro0d-qplUAuR-cllzR8XmXCcEBg
hash:      37334c5c02c3caf40fdca9e78d00e3d0f26c2f950bc930059129b22049713ea4
```

## undefined-field

A rating carrying a field the rules do not define.

Signed with: alice-recovered.

```
payload:   {"ack":["342dea3dbb0e6aa23a3f69a51a90f111ad7f7e085c0aa6d081046a5579ec819b"],"body":"","id":"64b050b3d5a2025b44687d3baff2d67a5ba634c3251f8b92bc421efff71ee71c","note":"Hello.","pubkey":"s4QVXvEpTj_ZBxXLun1A-tCxqIDhRvU1URnZZRHnYLE","scores":{},"ts":1790203300,"type":"reputablechat:attestation:v0.001"}
signature: UIQKaEbIN4XmMw5tNMLT669v_0PD6jFYwfQtrM--zGeFvNXgO6IKsxKtXqoUwJgFmE-3uSW9sulTVeWG7p_FCg
hash:      fa5e09d44ac1235b8ab8fb6b49a5ad3c34f3ddf011e55800252488d7f363e17a
```

## content-in-body

A rating with something in its body, which has a use only on an identity declaration, a key change and a release.

Signed with: alice-recovered.

```
payload:   {"ack":["342dea3dbb0e6aa23a3f69a51a90f111ad7f7e085c0aa6d081046a5579ec819b"],"body":"Hello.","id":"64b050b3d5a2025b44687d3baff2d67a5ba634c3251f8b92bc421efff71ee71c","pubkey":"s4QVXvEpTj_ZBxXLun1A-tCxqIDhRvU1URnZZRHnYLE","scores":{},"ts":1790203300,"type":"reputablechat:attestation:v0.001"}
signature: 0DnmPY9LvEomoAA-Vu6Xb_nnlUTd_upJhcEQMF17lf8MTIVVs_ig_Nn7NUa-O8QZas86QSEgi6ioxuSpcmO-CA
hash:      7129f58e25ee0fd0d1cbf9ab86bbd467ddf84cc463aadb7438051c8b13266465
```

## undefined-notice

A notice of a kind the rules do not define.

Signed with: alice-recovered.

```
payload:   {"ack":["342dea3dbb0e6aa23a3f69a51a90f111ad7f7e085c0aa6d081046a5579ec819b"],"body":"","id":"64b050b3d5a2025b44687d3baff2d67a5ba634c3251f8b92bc421efff71ee71c","kind":"outage","pubkey":"s4QVXvEpTj_ZBxXLun1A-tCxqIDhRvU1URnZZRHnYLE","ts":1790203300,"type":"reputablechat:notice:v0.001"}
signature: F8vPFEC9PPqyfjE-e0s569EGN151Iqk73--FOYiMxWpJsP55Bvz47t7pfSSDTf1dx7Ngz_WqFLfwiCrTq4kxDA
hash:      2c8def64923f72c2c1de60ee84629a7f45653c382e57c574fc4b504ead558eb7
```
