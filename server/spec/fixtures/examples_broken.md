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
payload:   {"ack":["0064d8ee3c7e28d346bcc53b9fed330654f91553811182023dda5182c5d00fdf"],"body":"","id":"7aae487f27160126f02b1055693bdc3cacbee604e397458f3d8e77abe210da92","pubkey":"kGG17NiNWujZki2cS5D2SAm5B4AYvbNxB1DlAbWY9dU","ts":1790202880,"type":"reputablechat:heartbeat:v0.001"}
signature: ensehJ2vTMW3tqKXeHA0z4bXaeFYV6Ws6hhW3Oh6ix8y8ZIVX4aVigGKwf6W7wtzMVzhpkEKLWeKhNXhGKxeBg
hash:      7115e994c3b884147779a2cf35a3e26af5055233cc878695a3ef48290988b774
```

## unsorted

A record whose ack is in descending order, where the rules require it sorted.

Signed with: alice-recovered.

```
payload:   {"ack":["d0b43493ab9a09417f8fb3ee7a96bce186c2b02354d474f7e8b2989ab46dc9d7","b0d0615550a26a810916846de796dfc67f3c3bfe499dc204758d559696fb0b9d","6dd853dcc16739d3c24d0534a16c46215da2e602fbd481e4fa41ce8f5b3be753"],"body":"","id":"64b050b3d5a2025b44687d3baff2d67a5ba634c3251f8b92bc421efff71ee71c","pubkey":"s4QVXvEpTj_ZBxXLun1A-tCxqIDhRvU1URnZZRHnYLE","scores":{},"ts":1790203300,"type":"reputablechat:attestation:v0.001"}
signature: h8w2_FqLVUJFWpiYhPnsn4DJorSdV__qJpV7kStEmRKo8-DTru8rfAjRzOpxUSvlufCVWJpKf7jOEXBc-hKKCA
hash:      3229fc27346098ea682584e45d899b0a8fb27d6a41bcb5db5ace89dd4ded9a45
```

## unbalanced

A transfer that spends 99 and makes 98, where the rules require them to add up.

Signed with: alice-recovered.

```
payload:   {"ack":["d0b43493ab9a09417f8fb3ee7a96bce186c2b02354d474f7e8b2989ab46dc9d7"],"body":"","id":"64b050b3d5a2025b44687d3baff2d67a5ba634c3251f8b92bc421efff71ee71c","pubkey":"s4QVXvEpTj_ZBxXLun1A-tCxqIDhRvU1URnZZRHnYLE","scores":{},"transfer":{"currency":"4273a9c984e6fb5584c05db73a48ba07134455fd3764140c11be53c40be3c05c","in":["1369adc6195fb47755a1b9c7d0a91e3bfd52917a9243cdba9f195933d053257e"],"out":[{"to":"64b050b3d5a2025b44687d3baff2d67a5ba634c3251f8b92bc421efff71ee71c","value":"98"}]},"ts":1790203360,"type":"reputablechat:attestation:v0.001"}
signature: Un7vQkRyLO1JYyUM-RzX-ooVsYZR3m-gRK51kPwM-Xv0rHtcb2MToQdUqif310YyQJw8wllGxO3KOhRh5JEmCA
hash:      e5fe5e3040d7089a28ebac58fb77694dc23f295a9f4b4752ab8203609269ea25
```

## overlong-file

An avatar whose file is 256 bytes, one over the limit.

Signed with: alice-recovered.

```
payload:   {"ack":["d0b43493ab9a09417f8fb3ee7a96bce186c2b02354d474f7e8b2989ab46dc9d7"],"body":"","file":["aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"],"id":"64b050b3d5a2025b44687d3baff2d67a5ba634c3251f8b92bc421efff71ee71c","pubkey":"s4QVXvEpTj_ZBxXLun1A-tCxqIDhRvU1URnZZRHnYLE","title":"Alice","ts":1790203300,"type":"reputablechat:identity:v0.001"}
signature: wCAiio5JbnMs8mzCnmBuIKATsZRrqcFee_LGHN5jDokkxHI9SiEfgZWkG99P710QTWy6IDsV25BEHWyNfdD6Bw
hash:      c62c009c3b6f1e5d0579e1593c9314a433182e7b21be2af98ec6a7bf043beed5
```

## file-control-character

An avatar whose file name holds a control character, which Text may not.

Signed with: alice-recovered.

```
payload:   {"ack":["d0b43493ab9a09417f8fb3ee7a96bce186c2b02354d474f7e8b2989ab46dc9d7"],"body":"","file":["aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.bell\u0007.png"],"id":"64b050b3d5a2025b44687d3baff2d67a5ba634c3251f8b92bc421efff71ee71c","pubkey":"s4QVXvEpTj_ZBxXLun1A-tCxqIDhRvU1URnZZRHnYLE","title":"Alice","ts":1790203300,"type":"reputablechat:identity:v0.001"}
signature: d7piCNON_LKqJrAf06kSBGv-Kr8wGHdBHI4VUAXDLNSWXMpREc2Sx1JSwOSl6vJ7X6taet5L5whxc53qfakLBQ
hash:      f8e296ff3771e166142c39ec3461386f46fe30d8f0f6f0965488805cb9673199
```

## message

A chat message, signed in the form of a record. Messages stay with the server that serves them, and `message` is no record type.

Signed with: alice-recovered.

```
payload:   {"ack":["d0b43493ab9a09417f8fb3ee7a96bce186c2b02354d474f7e8b2989ab46dc9d7"],"body":"Hello.","id":"64b050b3d5a2025b44687d3baff2d67a5ba634c3251f8b92bc421efff71ee71c","pubkey":"s4QVXvEpTj_ZBxXLun1A-tCxqIDhRvU1URnZZRHnYLE","ts":1790203300,"type":"reputablechat:message:v0.001"}
signature: iSBDD45Wm-B6yLNqxfiIww_C97pmYnStzBAPo2D_WV8iicSWdfHbRJI56dcvi8UdAW5efWOUvxUGt33Uqyy4AQ
hash:      68de5b551d4c409d9c701501ca45529001d4352f2c383a2208028de1eda9d68c
```

## app-label

A rating whose type names the app it came from.

Signed with: alice-recovered.

```
payload:   {"ack":["d0b43493ab9a09417f8fb3ee7a96bce186c2b02354d474f7e8b2989ab46dc9d7"],"body":"","id":"64b050b3d5a2025b44687d3baff2d67a5ba634c3251f8b92bc421efff71ee71c","pubkey":"s4QVXvEpTj_ZBxXLun1A-tCxqIDhRvU1URnZZRHnYLE","scores":{},"ts":1790203300,"type":"reputablechat:attestation:v0.001:chat"}
signature: Q3QhRb9IvFzNdySNsedvFLG7eyEd9INuMvB6SRB7ITAjRVReeecfbqsd3GexC2V3vP8ndj6sgdC6pt1lEFE8Ag
hash:      5cb2344eba278ed49624f94108330dcc560f1530a6a5d6a3ee76761b2e1b0b7e
```

## undefined-field

A rating carrying a field the rules do not define.

Signed with: alice-recovered.

```
payload:   {"ack":["d0b43493ab9a09417f8fb3ee7a96bce186c2b02354d474f7e8b2989ab46dc9d7"],"body":"","id":"64b050b3d5a2025b44687d3baff2d67a5ba634c3251f8b92bc421efff71ee71c","note":"Hello.","pubkey":"s4QVXvEpTj_ZBxXLun1A-tCxqIDhRvU1URnZZRHnYLE","scores":{},"ts":1790203300,"type":"reputablechat:attestation:v0.001"}
signature: duau4RkvOmmCnak7jD0s_6Jyw1_IIRFiGCrII8IYnsxN5gyjM2COORvgoHJRrSypnmVib5ZvNwLVhWf4-uNDDw
hash:      39e7973cd8f4cbf2cfe55f7c543d010e9a1eab8017cf810413f3fbeeb57b0b34
```

## content-in-body

A rating with something in its body, which has a use only on an identity declaration, a key change and a release.

Signed with: alice-recovered.

```
payload:   {"ack":["d0b43493ab9a09417f8fb3ee7a96bce186c2b02354d474f7e8b2989ab46dc9d7"],"body":"Hello.","id":"64b050b3d5a2025b44687d3baff2d67a5ba634c3251f8b92bc421efff71ee71c","pubkey":"s4QVXvEpTj_ZBxXLun1A-tCxqIDhRvU1URnZZRHnYLE","scores":{},"ts":1790203300,"type":"reputablechat:attestation:v0.001"}
signature: iRDcOZrNIDOTRCAZ3fmJecjRn6lvyJFN5Ve8GjPW78l_ZqFmM3mNnd_Y0Fj_fIlTsLyehJsPcdzQMaTIAPeCAA
hash:      8c1b35f5b9edee7453b8ea0f59b59cf16ed76be389bffb4c0c144ba73b69ae9c
```

## undefined-notice

A notice of a kind the rules do not define.

Signed with: alice-recovered.

```
payload:   {"ack":["d0b43493ab9a09417f8fb3ee7a96bce186c2b02354d474f7e8b2989ab46dc9d7"],"body":"","id":"64b050b3d5a2025b44687d3baff2d67a5ba634c3251f8b92bc421efff71ee71c","kind":"outage","pubkey":"s4QVXvEpTj_ZBxXLun1A-tCxqIDhRvU1URnZZRHnYLE","ts":1790203300,"type":"reputablechat:notice:v0.001"}
signature: kI1fncuKv8Ol9yyEkBakF3jppEFc_Kozz08PLSXHdyEvrnFv0zJ4IEnjDUSNFuZ1dickhI0U8xlKyfLf6nzUDQ
hash:      66c598d2703a41daafdb73d5cfc9fd896cfa9495630a61e920034b35cc8ccfe1
```
