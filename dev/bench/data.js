window.BENCHMARK_DATA = {
  "lastUpdate": 1796778809278,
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
          "id": "02fdc586271ee0f96b2df39d79913d3a38657e68",
          "message": "Merge pull request #609 from zcash/release/orchard-0.17.0-pre.0\n\nRelease orchard version 0.17.0-pre.0",
          "timestamp": "2026-12-08T17:51:20-07:00",
          "tree_id": "bbd6e69b9f9220d546bf1f36e28285d106f5b50d",
          "url": "https://github.com/zcash/orchard/commit/02fdc586271ee0f96b2df39d79913d3a38657e68"
        },
        "date": 1796778808372,
        "tool": "cargo",
        "benches": [
          {
            "name": "proving/bundle/1",
            "value": 2546517012,
            "range": "± 48795221",
            "unit": "ns/iter"
          },
          {
            "name": "proving/bundle/2",
            "value": 2507051244,
            "range": "± 104735251",
            "unit": "ns/iter"
          },
          {
            "name": "proving/bundle/3",
            "value": 3593316581,
            "range": "± 105652497",
            "unit": "ns/iter"
          },
          {
            "name": "proving/bundle/4",
            "value": 4673721026,
            "range": "± 8168114",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/1",
            "value": 18952256,
            "range": "± 218209",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/2",
            "value": 18962412,
            "range": "± 253955",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/3",
            "value": 21842842,
            "range": "± 250372",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/4",
            "value": 24753514,
            "range": "± 1715998",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine",
            "value": 79365,
            "range": "± 569",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_level/1",
            "value": 79325,
            "range": "± 303",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_level/32",
            "value": 2538525,
            "range": "± 3772",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_level/256",
            "value": 20330942,
            "range": "± 171091",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/1",
            "value": 71165,
            "range": "± 791",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/16",
            "value": 751065,
            "range": "± 50982",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/64",
            "value": 1928408,
            "range": "± 35482",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/128",
            "value": 3843315,
            "range": "± 102242",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/512",
            "value": 15328725,
            "range": "± 293195",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/2048",
            "value": 61306389,
            "range": "± 7474325",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/8192",
            "value": 245488593,
            "range": "± 1917319",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/32768",
            "value": 983963303,
            "range": "± 29764429",
            "unit": "ns/iter"
          },
          {
            "name": "note-decryption/valid",
            "value": 992588,
            "range": "± 21816",
            "unit": "ns/iter"
          },
          {
            "name": "note-decryption/invalid",
            "value": 103656,
            "range": "± 637",
            "unit": "ns/iter"
          },
          {
            "name": "note-decryption/compact-valid",
            "value": 989002,
            "range": "± 7823",
            "unit": "ns/iter"
          },
          {
            "name": "compact-note-decryption/invalid",
            "value": 1093038747,
            "range": "± 2441975",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/valid/10",
            "value": 10000604,
            "range": "± 287705",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/invalid/10",
            "value": 1116708,
            "range": "± 13169",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-valid/10",
            "value": 9974398,
            "range": "± 81840",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-invalid/10",
            "value": 1084365,
            "range": "± 28709",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/valid/50",
            "value": 49962981,
            "range": "± 139242",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/invalid/50",
            "value": 5507357,
            "range": "± 15029",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-valid/50",
            "value": 49833153,
            "range": "± 818463",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-invalid/50",
            "value": 5342902,
            "range": "± 33806",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/valid/100",
            "value": 99860985,
            "range": "± 1337278",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/invalid/100",
            "value": 10995335,
            "range": "± 231875",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-valid/100",
            "value": 99573286,
            "range": "± 681372",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-invalid/100",
            "value": 10656627,
            "range": "± 74351",
            "unit": "ns/iter"
          },
          {
            "name": "orchard-k11/prove-one-action",
            "value": 3305402831,
            "range": "± 4037445",
            "unit": "ns/iter"
          },
          {
            "name": "derive_fvk",
            "value": 382400,
            "range": "± 3414",
            "unit": "ns/iter"
          },
          {
            "name": "default_address",
            "value": 320029,
            "range": "± 1998",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh",
            "value": 79620,
            "range": "± 280",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/1",
            "value": 79286,
            "range": "± 380",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/1",
            "value": 71145,
            "range": "± 1586",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/2",
            "value": 158649,
            "range": "± 1940",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/2",
            "value": 140790,
            "range": "± 1294",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/4",
            "value": 317545,
            "range": "± 2446",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/4",
            "value": 280975,
            "range": "± 1126",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/8",
            "value": 635757,
            "range": "± 2776",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/8",
            "value": 560471,
            "range": "± 2548",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/16",
            "value": 1271472,
            "range": "± 38867",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/16",
            "value": 1120547,
            "range": "± 11914",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/32",
            "value": 2542191,
            "range": "± 10956",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/32",
            "value": 2239110,
            "range": "± 19338",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/64",
            "value": 5080231,
            "range": "± 16695",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/64",
            "value": 4479769,
            "range": "± 36797",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/128",
            "value": 10159578,
            "range": "± 280837",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/128",
            "value": 8943935,
            "range": "± 89704",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/256",
            "value": 20327180,
            "range": "± 134248",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/256",
            "value": 17904977,
            "range": "± 58287",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/512",
            "value": 40646645,
            "range": "± 228135",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/512",
            "value": 35774524,
            "range": "± 279870",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/zero",
            "value": 9,
            "range": "± 0",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/fee",
            "value": 722,
            "range": "± 2",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/negative_fee",
            "value": 733,
            "range": "± 3",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/i64_min",
            "value": 50,
            "range": "± 1",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/u64_max",
            "value": 397,
            "range": "± 1",
            "unit": "ns/iter"
          }
        ]
      }
    ]
  }
}