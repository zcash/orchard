window.BENCHMARK_DATA = {
  "lastUpdate": 1797231730544,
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
          "id": "e6438266aae4ea2583cec9f06d6327579dc4da7a",
          "message": "Merge pull request #611 from zcash/dw/deferred-anchor-hardening\n\nHarden the deferred-anchor PCZT flow (ZIP 374)",
          "timestamp": "2026-12-13T23:41:49-07:00",
          "tree_id": "1ac4cb7618bad044df1cb5fc9101454dca2307ae",
          "url": "https://github.com/zcash/orchard/commit/e6438266aae4ea2583cec9f06d6327579dc4da7a"
        },
        "date": 1797231729396,
        "tool": "cargo",
        "benches": [
          {
            "name": "proving/bundle/1",
            "value": 2056225259,
            "range": "± 15723993",
            "unit": "ns/iter"
          },
          {
            "name": "proving/bundle/2",
            "value": 2055086547,
            "range": "± 3361778",
            "unit": "ns/iter"
          },
          {
            "name": "proving/bundle/3",
            "value": 2943012571,
            "range": "± 13313797",
            "unit": "ns/iter"
          },
          {
            "name": "proving/bundle/4",
            "value": 3828031537,
            "range": "± 24227661",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/1",
            "value": 15813480,
            "range": "± 376915",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/2",
            "value": 16024484,
            "range": "± 359472",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/3",
            "value": 18272514,
            "range": "± 204753",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/4",
            "value": 20591938,
            "range": "± 211500",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine",
            "value": 66370,
            "range": "± 2100",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_level/1",
            "value": 66359,
            "range": "± 221",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_level/32",
            "value": 2123777,
            "range": "± 52541",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_level/256",
            "value": 16986241,
            "range": "± 109592",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/1",
            "value": 59340,
            "range": "± 1097",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/16",
            "value": 620469,
            "range": "± 39370",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/64",
            "value": 1568558,
            "range": "± 30702",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/128",
            "value": 3127364,
            "range": "± 70678",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/512",
            "value": 12477884,
            "range": "± 265161",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/2048",
            "value": 49824568,
            "range": "± 763725",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/8192",
            "value": 199465468,
            "range": "± 1601912",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/32768",
            "value": 800084479,
            "range": "± 3340605",
            "unit": "ns/iter"
          },
          {
            "name": "note-decryption/valid",
            "value": 844186,
            "range": "± 3862",
            "unit": "ns/iter"
          },
          {
            "name": "note-decryption/invalid",
            "value": 89478,
            "range": "± 874",
            "unit": "ns/iter"
          },
          {
            "name": "note-decryption/compact-valid",
            "value": 842069,
            "range": "± 7396",
            "unit": "ns/iter"
          },
          {
            "name": "compact-note-decryption/invalid",
            "value": 936875087,
            "range": "± 2209028",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/valid/10",
            "value": 8508023,
            "range": "± 19566",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/invalid/10",
            "value": 961778,
            "range": "± 3811",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-valid/10",
            "value": 8490410,
            "range": "± 124700",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-invalid/10",
            "value": 931508,
            "range": "± 2969",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/valid/50",
            "value": 42479646,
            "range": "± 286916",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/invalid/50",
            "value": 4743390,
            "range": "± 119141",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-valid/50",
            "value": 42372713,
            "range": "± 68470",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-invalid/50",
            "value": 4592891,
            "range": "± 23227",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/valid/100",
            "value": 84961186,
            "range": "± 323700",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/invalid/100",
            "value": 9484753,
            "range": "± 87999",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-valid/100",
            "value": 84756513,
            "range": "± 530626",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-invalid/100",
            "value": 9165698,
            "range": "± 53607",
            "unit": "ns/iter"
          },
          {
            "name": "orchard-k11/prove-one-action",
            "value": 2790736148,
            "range": "± 5150331",
            "unit": "ns/iter"
          },
          {
            "name": "derive_fvk",
            "value": 325333,
            "range": "± 7828",
            "unit": "ns/iter"
          },
          {
            "name": "default_address",
            "value": 273224,
            "range": "± 721",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh",
            "value": 66305,
            "range": "± 333",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/1",
            "value": 66372,
            "range": "± 1600",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/1",
            "value": 59359,
            "range": "± 401",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/2",
            "value": 132747,
            "range": "± 1283",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/2",
            "value": 117665,
            "range": "± 1352",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/4",
            "value": 265502,
            "range": "± 4909",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/4",
            "value": 234490,
            "range": "± 2385",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/8",
            "value": 531317,
            "range": "± 1095",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/8",
            "value": 468040,
            "range": "± 3532",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/16",
            "value": 1062737,
            "range": "± 7374",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/16",
            "value": 935636,
            "range": "± 9474",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/32",
            "value": 2126827,
            "range": "± 14735",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/32",
            "value": 1871243,
            "range": "± 16916",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/64",
            "value": 4255447,
            "range": "± 25883",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/64",
            "value": 3736468,
            "range": "± 22783",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/128",
            "value": 8500809,
            "range": "± 17389",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/128",
            "value": 7473683,
            "range": "± 16349",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/256",
            "value": 17008293,
            "range": "± 117370",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/256",
            "value": 14950252,
            "range": "± 89437",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/512",
            "value": 34025249,
            "range": "± 125605",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/512",
            "value": 29910721,
            "range": "± 268223",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/zero",
            "value": 7,
            "range": "± 0",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/fee",
            "value": 613,
            "range": "± 1",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/negative_fee",
            "value": 617,
            "range": "± 2",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/i64_min",
            "value": 38,
            "range": "± 0",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/u64_max",
            "value": 330,
            "range": "± 1",
            "unit": "ns/iter"
          }
        ]
      }
    ]
  }
}