window.BENCHMARK_DATA = {
  "lastUpdate": 1796328801599,
  "repoUrl": "https://github.com/zcash/orchard",
  "entries": {
    "Orchard Benchmarks": [
      {
        "commit": {
          "author": {
            "email": "john@coldnoise.net",
            "name": "John",
            "username": "nullcopy"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "690ad39410aee6880e82fb1e74f0fbce83dd8c1b",
          "message": "Merge pull request #603 from zcash/dw/agents-md-recap-compare-link\n\nAGENTS.md: recap reviewer commits before merging",
          "timestamp": "2026-12-03T13:55:20-06:00",
          "tree_id": "fa4bb8e12cc0193dc4584e6c71919332c56093b0",
          "url": "https://github.com/zcash/orchard/commit/690ad39410aee6880e82fb1e74f0fbce83dd8c1b"
        },
        "date": 1796328799988,
        "tool": "cargo",
        "benches": [
          {
            "name": "proving/bundle/1",
            "value": 2509212894,
            "range": "± 208441648",
            "unit": "ns/iter"
          },
          {
            "name": "proving/bundle/2",
            "value": 2503545406,
            "range": "± 3779170",
            "unit": "ns/iter"
          },
          {
            "name": "proving/bundle/3",
            "value": 3590487786,
            "range": "± 14461422",
            "unit": "ns/iter"
          },
          {
            "name": "proving/bundle/4",
            "value": 4682882986,
            "range": "± 81273785",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/1",
            "value": 19021583,
            "range": "± 226343",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/2",
            "value": 19083401,
            "range": "± 1806047",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/3",
            "value": 21806833,
            "range": "± 388502",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/4",
            "value": 24813868,
            "range": "± 522602",
            "unit": "ns/iter"
          },
          {
            "name": "note-decryption/valid",
            "value": 1160915,
            "range": "± 9311",
            "unit": "ns/iter"
          },
          {
            "name": "note-decryption/invalid",
            "value": 103282,
            "range": "± 560",
            "unit": "ns/iter"
          },
          {
            "name": "note-decryption/compact-valid",
            "value": 1155269,
            "range": "± 39233",
            "unit": "ns/iter"
          },
          {
            "name": "compact-note-decryption/invalid",
            "value": 1098229291,
            "range": "± 2303531",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/valid/10",
            "value": 11657202,
            "range": "± 110933",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/invalid/10",
            "value": 1120259,
            "range": "± 6720",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-valid/10",
            "value": 11633086,
            "range": "± 212856",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-invalid/10",
            "value": 1086769,
            "range": "± 15758",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/valid/50",
            "value": 58177037,
            "range": "± 711703",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/invalid/50",
            "value": 5525242,
            "range": "± 85221",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-valid/50",
            "value": 58109235,
            "range": "± 534158",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-invalid/50",
            "value": 5356145,
            "range": "± 25933",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/valid/100",
            "value": 116421540,
            "range": "± 592518",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/invalid/100",
            "value": 11023593,
            "range": "± 52618",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-valid/100",
            "value": 116178584,
            "range": "± 290449",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-invalid/100",
            "value": 10691565,
            "range": "± 79109",
            "unit": "ns/iter"
          },
          {
            "name": "orchard-k11/prove-one-action",
            "value": 3315748111,
            "range": "± 3605413",
            "unit": "ns/iter"
          },
          {
            "name": "derive_fvk",
            "value": 381115,
            "range": "± 1033",
            "unit": "ns/iter"
          },
          {
            "name": "default_address",
            "value": 406766,
            "range": "± 1417",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh",
            "value": 117635,
            "range": "± 543",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/1",
            "value": 117774,
            "range": "± 1343",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/1",
            "value": 118423,
            "range": "± 1098",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/2",
            "value": 235513,
            "range": "± 8167",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/2",
            "value": 228430,
            "range": "± 5330",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/4",
            "value": 471978,
            "range": "± 4415",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/4",
            "value": 448119,
            "range": "± 3990",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/8",
            "value": 943419,
            "range": "± 6715",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/8",
            "value": 888644,
            "range": "± 5793",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/16",
            "value": 1885504,
            "range": "± 11294",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/16",
            "value": 1770610,
            "range": "± 10422",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/32",
            "value": 3770630,
            "range": "± 27177",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/32",
            "value": 3532432,
            "range": "± 25217",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/64",
            "value": 7542413,
            "range": "± 73382",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/64",
            "value": 7055767,
            "range": "± 51177",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/128",
            "value": 15112637,
            "range": "± 50426",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/128",
            "value": 14104858,
            "range": "± 79525",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/256",
            "value": 30199309,
            "range": "± 351568",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/256",
            "value": 28227848,
            "range": "± 117051",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/512",
            "value": 60397565,
            "range": "± 700544",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/512",
            "value": 56377863,
            "range": "± 500150",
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
            "value": 724,
            "range": "± 1",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/negative_fee",
            "value": 732,
            "range": "± 5",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/i64_min",
            "value": 50,
            "range": "± 0",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/u64_max",
            "value": 389,
            "range": "± 6",
            "unit": "ns/iter"
          }
        ]
      }
    ]
  }
}