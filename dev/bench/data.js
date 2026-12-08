window.BENCHMARK_DATA = {
  "lastUpdate": 1796763289883,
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
          "id": "c686a16ca2214c849c7a1a8bedb1a195e0877282",
          "message": "Merge pull request #608 from zcash/merge/0.16.x\n\nMerge `maint/0.16.x` into `main`",
          "timestamp": "2026-12-08T14:37:32-06:00",
          "tree_id": "8339d3d502ea7c1c0019bbb4722c24e2c9fdbfb1",
          "url": "https://github.com/zcash/orchard/commit/c686a16ca2214c849c7a1a8bedb1a195e0877282"
        },
        "date": 1796763288860,
        "tool": "cargo",
        "benches": [
          {
            "name": "proving/bundle/1",
            "value": 1410277733,
            "range": "± 9878681",
            "unit": "ns/iter"
          },
          {
            "name": "proving/bundle/2",
            "value": 1392463726,
            "range": "± 5796759",
            "unit": "ns/iter"
          },
          {
            "name": "proving/bundle/3",
            "value": 1985138332,
            "range": "± 18233862",
            "unit": "ns/iter"
          },
          {
            "name": "proving/bundle/4",
            "value": 2558532718,
            "range": "± 29382776",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/1",
            "value": 10712997,
            "range": "± 241620",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/2",
            "value": 10715369,
            "range": "± 174776",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/3",
            "value": 12467911,
            "range": "± 243386",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/4",
            "value": 13809067,
            "range": "± 279066",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine",
            "value": 48473,
            "range": "± 929",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_level/1",
            "value": 49477,
            "range": "± 2729",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_level/32",
            "value": 1588878,
            "range": "± 141586",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_level/256",
            "value": 12260617,
            "range": "± 356924",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/1",
            "value": 45003,
            "range": "± 1364",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/16",
            "value": 429419,
            "range": "± 19268",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/64",
            "value": 1091289,
            "range": "± 38445",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/128",
            "value": 2130314,
            "range": "± 53838",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/512",
            "value": 8597338,
            "range": "± 207294",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/2048",
            "value": 34399209,
            "range": "± 678961",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/8192",
            "value": 137788767,
            "range": "± 2431720",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/32768",
            "value": 547807885,
            "range": "± 7518226",
            "unit": "ns/iter"
          },
          {
            "name": "note-decryption/valid",
            "value": 609860,
            "range": "± 118523",
            "unit": "ns/iter"
          },
          {
            "name": "note-decryption/invalid",
            "value": 63446,
            "range": "± 2947",
            "unit": "ns/iter"
          },
          {
            "name": "note-decryption/compact-valid",
            "value": 607770,
            "range": "± 11597",
            "unit": "ns/iter"
          },
          {
            "name": "compact-note-decryption/invalid",
            "value": 663550381,
            "range": "± 10998258",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/valid/10",
            "value": 6071671,
            "range": "± 546765",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/invalid/10",
            "value": 694064,
            "range": "± 25519",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-valid/10",
            "value": 6129912,
            "range": "± 249830",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-invalid/10",
            "value": 672808,
            "range": "± 31126",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/valid/50",
            "value": 30645083,
            "range": "± 1391021",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/invalid/50",
            "value": 3445416,
            "range": "± 156873",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-valid/50",
            "value": 30625036,
            "range": "± 1648819",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-invalid/50",
            "value": 3246237,
            "range": "± 87304",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/valid/100",
            "value": 60816309,
            "range": "± 1228498",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/invalid/100",
            "value": 6849211,
            "range": "± 246401",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-valid/100",
            "value": 61232658,
            "range": "± 1060989",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-invalid/100",
            "value": 6582181,
            "range": "± 399394",
            "unit": "ns/iter"
          },
          {
            "name": "orchard-k11/prove-one-action",
            "value": 1866415661,
            "range": "± 25150512",
            "unit": "ns/iter"
          },
          {
            "name": "derive_fvk",
            "value": 235202,
            "range": "± 34788",
            "unit": "ns/iter"
          },
          {
            "name": "default_address",
            "value": 194485,
            "range": "± 4392",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh",
            "value": 49548,
            "range": "± 827",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/1",
            "value": 49690,
            "range": "± 1704",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/1",
            "value": 43736,
            "range": "± 1088",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/2",
            "value": 96521,
            "range": "± 1940",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/2",
            "value": 85835,
            "range": "± 9648",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/4",
            "value": 193753,
            "range": "± 3643",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/4",
            "value": 177952,
            "range": "± 6443",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/8",
            "value": 396919,
            "range": "± 33016",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/8",
            "value": 345821,
            "range": "± 26048",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/16",
            "value": 775196,
            "range": "± 22507",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/16",
            "value": 702502,
            "range": "± 59671",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/32",
            "value": 1541104,
            "range": "± 100417",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/32",
            "value": 1408188,
            "range": "± 68264",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/64",
            "value": 3163201,
            "range": "± 160296",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/64",
            "value": 2773129,
            "range": "± 54869",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/128",
            "value": 6359831,
            "range": "± 561645",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/128",
            "value": 5663597,
            "range": "± 358581",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/256",
            "value": 12664559,
            "range": "± 166016",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/256",
            "value": 11315344,
            "range": "± 579448",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/512",
            "value": 25359960,
            "range": "± 1578967",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/512",
            "value": 22596013,
            "range": "± 1539239",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/zero",
            "value": 4,
            "range": "± 0",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/fee",
            "value": 428,
            "range": "± 26",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/negative_fee",
            "value": 436,
            "range": "± 7",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/i64_min",
            "value": 28,
            "range": "± 0",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/u64_max",
            "value": 235,
            "range": "± 9",
            "unit": "ns/iter"
          }
        ]
      }
    ]
  }
}