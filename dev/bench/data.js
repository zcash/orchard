window.BENCHMARK_DATA = {
  "lastUpdate": 1797485616338,
  "repoUrl": "https://github.com/zcash/orchard",
  "entries": {
    "Orchard Benchmarks": [
      {
        "commit": {
          "author": {
            "email": "daira@jacaranda.org",
            "name": "Daira-Emma Hopwood",
            "username": "daira"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "a8a1880230faa6c4ce45b6149fe7f9fa0085aced",
          "message": "Merge pull request #547 from mitschabaude-bot/ironwood-fixture-dump\n\nAdd reproducible Ironwood Action fixture dumps",
          "timestamp": "2026-12-17T05:16:37Z",
          "tree_id": "f707e4051a21dd586b0e2b2d0722ea811868b49b",
          "url": "https://github.com/zcash/orchard/commit/a8a1880230faa6c4ce45b6149fe7f9fa0085aced"
        },
        "date": 1797485615030,
        "tool": "cargo",
        "benches": [
          {
            "name": "proving/bundle/1",
            "value": 1349932671,
            "range": "± 20032802",
            "unit": "ns/iter"
          },
          {
            "name": "proving/bundle/2",
            "value": 1346495392,
            "range": "± 20458199",
            "unit": "ns/iter"
          },
          {
            "name": "proving/bundle/3",
            "value": 1932431133,
            "range": "± 16171446",
            "unit": "ns/iter"
          },
          {
            "name": "proving/bundle/4",
            "value": 2552701835,
            "range": "± 35274377",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/1",
            "value": 10803407,
            "range": "± 162983",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/2",
            "value": 10758001,
            "range": "± 227530",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/3",
            "value": 12392784,
            "range": "± 232567",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/4",
            "value": 14091748,
            "range": "± 304568",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine",
            "value": 49688,
            "range": "± 704",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_level/1",
            "value": 49462,
            "range": "± 662",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_level/32",
            "value": 1592415,
            "range": "± 27017",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_level/256",
            "value": 12595336,
            "range": "± 227428",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/1",
            "value": 44704,
            "range": "± 1668",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/16",
            "value": 432317,
            "range": "± 20450",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/64",
            "value": 1083351,
            "range": "± 30225",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/128",
            "value": 2151707,
            "range": "± 47991",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/512",
            "value": 8566873,
            "range": "± 166503",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/2048",
            "value": 33591074,
            "range": "± 853724",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/8192",
            "value": 137715484,
            "range": "± 4108987",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh/combine_pairs/32768",
            "value": 557899123,
            "range": "± 9011336",
            "unit": "ns/iter"
          },
          {
            "name": "note-decryption/valid",
            "value": 597126,
            "range": "± 17422",
            "unit": "ns/iter"
          },
          {
            "name": "note-decryption/invalid",
            "value": 61792,
            "range": "± 1752",
            "unit": "ns/iter"
          },
          {
            "name": "note-decryption/compact-valid",
            "value": 583694,
            "range": "± 10546",
            "unit": "ns/iter"
          },
          {
            "name": "compact-note-decryption/invalid",
            "value": 660762345,
            "range": "± 11174084",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/valid/10",
            "value": 6049059,
            "range": "± 126030",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/invalid/10",
            "value": 664887,
            "range": "± 25670",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-valid/10",
            "value": 6248797,
            "range": "± 232083",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-invalid/10",
            "value": 681641,
            "range": "± 11002",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/valid/50",
            "value": 30987706,
            "range": "± 894036",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/invalid/50",
            "value": 3418791,
            "range": "± 46378",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-valid/50",
            "value": 30857426,
            "range": "± 1258959",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-invalid/50",
            "value": 3312943,
            "range": "± 78751",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/valid/100",
            "value": 62057642,
            "range": "± 1028407",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/invalid/100",
            "value": 6893206,
            "range": "± 115952",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-valid/100",
            "value": 61357962,
            "range": "± 794682",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-invalid/100",
            "value": 6617288,
            "range": "± 66280",
            "unit": "ns/iter"
          },
          {
            "name": "orchard-k11/prove-one-action",
            "value": 1870677407,
            "range": "± 8804746",
            "unit": "ns/iter"
          },
          {
            "name": "derive_fvk",
            "value": 236595,
            "range": "± 6955",
            "unit": "ns/iter"
          },
          {
            "name": "default_address",
            "value": 203171,
            "range": "± 3245",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh",
            "value": 54331,
            "range": "± 605",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/1",
            "value": 54719,
            "range": "± 1649",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/1",
            "value": 49502,
            "range": "± 891",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/2",
            "value": 107843,
            "range": "± 1604",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/2",
            "value": 98230,
            "range": "± 1306",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/4",
            "value": 214767,
            "range": "± 2915",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/4",
            "value": 194399,
            "range": "± 4092",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/8",
            "value": 432937,
            "range": "± 14627",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/8",
            "value": 390658,
            "range": "± 4970",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/16",
            "value": 868852,
            "range": "± 19078",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/16",
            "value": 780226,
            "range": "± 18303",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/32",
            "value": 1720947,
            "range": "± 43270",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/32",
            "value": 1546556,
            "range": "± 31557",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/64",
            "value": 3436130,
            "range": "± 71990",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/64",
            "value": 3076109,
            "range": "± 71230",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/128",
            "value": 6676543,
            "range": "± 277778",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/128",
            "value": 6172219,
            "range": "± 171619",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/256",
            "value": 13856782,
            "range": "± 233124",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/256",
            "value": 11974854,
            "range": "± 275359",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/512",
            "value": 27541667,
            "range": "± 858462",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/512",
            "value": 24772460,
            "range": "± 691583",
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
            "value": 431,
            "range": "± 19",
            "unit": "ns/iter"
          },
          {
            "name": "public_value_commitment/negative_fee",
            "value": 414,
            "range": "± 16",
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
            "value": 233,
            "range": "± 6",
            "unit": "ns/iter"
          }
        ]
      }
    ]
  }
}