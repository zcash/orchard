window.BENCHMARK_DATA = {
  "lastUpdate": 1797261411058,
  "repoUrl": "https://github.com/zcash/orchard",
  "entries": {
    "Orchard Benchmarks": [
      {
        "commit": {
          "author": {
            "email": "kris@nutty.land",
            "name": "Kris Nuttycombe",
            "username": "nuttycom"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "d89ecd879fbd5984e126257cc39564fba8a38bc1",
          "message": "Merge pull request #613 from zcash/release/orchard-0.17.0\n\nRelease orchard version 0.17.0",
          "timestamp": "2026-12-14T07:54:49-07:00",
          "tree_id": "9865be9441584b5d16f466049330536baf41d2eb",
          "url": "https://github.com/zcash/orchard/commit/d89ecd879fbd5984e126257cc39564fba8a38bc1"
        },
        "date": 1797261409966,
        "tool": "cargo",
        "benches": [
          {
            "name": "proving/bundle/1",
            "value": 2302899027,
            "range": "± 28961075",
            "unit": "ns/iter"
          },
          {
            "name": "proving/bundle/2",
            "value": 2301619902,
            "range": "± 10170929",
            "unit": "ns/iter"
          },
          {
            "name": "proving/bundle/3",
            "value": 3278204816,
            "range": "± 18296132",
            "unit": "ns/iter"
          },
          {
            "name": "proving/bundle/4",
            "value": 4262297098,
            "range": "± 15984727",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/1",
            "value": 19210347,
            "range": "± 183635",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/2",
            "value": 19332123,
            "range": "± 200566",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/3",
            "value": 22228652,
            "range": "± 220727",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/4",
            "value": 24969216,
            "range": "± 226856",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine",
            "value": 71286,
            "range": "± 1303",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_level/1",
            "value": 71086,
            "range": "± 744",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_level/32",
            "value": 2274596,
            "range": "± 20234",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_level/256",
            "value": 18196987,
            "range": "± 189449",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/1",
            "value": 63496,
            "range": "± 604",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/16",
            "value": 743192,
            "range": "± 47259",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/64",
            "value": 2020265,
            "range": "± 26742",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/128",
            "value": 4024099,
            "range": "± 44509",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/512",
            "value": 16030007,
            "range": "± 201001",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/2048",
            "value": 63961561,
            "range": "± 2001588",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/8192",
            "value": 256737931,
            "range": "± 1803308",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/32768",
            "value": 1026720879,
            "range": "± 6404901",
            "unit": "ns/iter"
          },
          {
            "name": "note-decryption/valid",
            "value": 903794,
            "range": "± 6848",
            "unit": "ns/iter"
          },
          {
            "name": "note-decryption/invalid",
            "value": 95056,
            "range": "± 681",
            "unit": "ns/iter"
          },
          {
            "name": "note-decryption/compact-valid",
            "value": 901043,
            "range": "± 4603",
            "unit": "ns/iter"
          },
          {
            "name": "compact-note-decryption/invalid",
            "value": 985274276,
            "range": "± 2017315",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/valid/10",
            "value": 9100001,
            "range": "± 73043",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/invalid/10",
            "value": 1023597,
            "range": "± 11859",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-valid/10",
            "value": 9079782,
            "range": "± 77338",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-invalid/10",
            "value": 991565,
            "range": "± 6761",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/valid/50",
            "value": 45434245,
            "range": "± 356745",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/invalid/50",
            "value": 5027694,
            "range": "± 21517",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-valid/50",
            "value": 45283776,
            "range": "± 274503",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-invalid/50",
            "value": 4868208,
            "range": "± 72462",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/valid/100",
            "value": 90782891,
            "range": "± 558006",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/invalid/100",
            "value": 10016984,
            "range": "± 38443",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-valid/100",
            "value": 90502511,
            "range": "± 464692",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-invalid/100",
            "value": 9715689,
            "range": "± 41523",
            "unit": "ns/iter"
          },
          {
            "name": "orchard-k11/prove-one-action",
            "value": 2885789091,
            "range": "± 7905552",
            "unit": "ns/iter"
          },
          {
            "name": "derive_fvk",
            "value": 343165,
            "range": "± 1800",
            "unit": "ns/iter"
          },
          {
            "name": "default_address",
            "value": 292246,
            "range": "± 1531",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh",
            "value": 71284,
            "range": "± 602",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/1",
            "value": 71288,
            "range": "± 1449",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/1",
            "value": 63728,
            "range": "± 610",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/2",
            "value": 142576,
            "range": "± 1590",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/2",
            "value": 125706,
            "range": "± 1443",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/4",
            "value": 285083,
            "range": "± 3898",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/4",
            "value": 250001,
            "range": "± 3668",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/8",
            "value": 570527,
            "range": "± 5010",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/8",
            "value": 498269,
            "range": "± 5888",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/16",
            "value": 1140246,
            "range": "± 8967",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/16",
            "value": 995277,
            "range": "± 12459",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/32",
            "value": 2280490,
            "range": "± 21036",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/32",
            "value": 1989548,
            "range": "± 21906",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/64",
            "value": 4563390,
            "range": "± 42721",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/64",
            "value": 3976847,
            "range": "± 43952",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/128",
            "value": 9119582,
            "range": "± 91694",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/128",
            "value": 7950308,
            "range": "± 71938",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/256",
            "value": 18240101,
            "range": "± 168039",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/256",
            "value": 15897228,
            "range": "± 168868",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/512",
            "value": 36539937,
            "range": "± 382937",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/512",
            "value": 31783185,
            "range": "± 277249",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/zero",
            "value": 6,
            "range": "± 0",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/fee",
            "value": 655,
            "range": "± 4",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/negative_fee",
            "value": 664,
            "range": "± 3",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/i64_min",
            "value": 45,
            "range": "± 0",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/u64_max",
            "value": 352,
            "range": "± 0",
            "unit": "ns/iter"
          }
        ]
      }
    ]
  }
}