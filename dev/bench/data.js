window.BENCHMARK_DATA = {
  "lastUpdate": 1796316563661,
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
          "id": "04044de3dd72cf9c22b0218aec78969a3d47da72",
          "message": "Merge pull request #598 from zcash/dw/agents-md-footprint-mutants\n\nAGENTS.md: keep the signing path small, and run cargo mutants",
          "timestamp": "2026-12-03T10:32:12-06:00",
          "tree_id": "0cd550a76b26a3913adb28f8a1fbccc73b3b5a03",
          "url": "https://github.com/zcash/orchard/commit/04044de3dd72cf9c22b0218aec78969a3d47da72"
        },
        "date": 1796316562749,
        "tool": "cargo",
        "benches": [
          {
            "name": "proving/bundle/1",
            "value": 2525335854,
            "range": "± 24034844",
            "unit": "ns/iter"
          },
          {
            "name": "proving/bundle/2",
            "value": 2526710991,
            "range": "± 56894171",
            "unit": "ns/iter"
          },
          {
            "name": "proving/bundle/3",
            "value": 3626995997,
            "range": "± 27365744",
            "unit": "ns/iter"
          },
          {
            "name": "proving/bundle/4",
            "value": 4689509838,
            "range": "± 98682424",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/1",
            "value": 19040350,
            "range": "± 299476",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/2",
            "value": 19246162,
            "range": "± 1621588",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/3",
            "value": 22009152,
            "range": "± 456767",
            "unit": "ns/iter"
          },
          {
            "name": "verifying/bundle/4",
            "value": 24955593,
            "range": "± 414226",
            "unit": "ns/iter"
          },
          {
            "name": "note-decryption/valid",
            "value": 1159204,
            "range": "± 16269",
            "unit": "ns/iter"
          },
          {
            "name": "note-decryption/invalid",
            "value": 103569,
            "range": "± 430",
            "unit": "ns/iter"
          },
          {
            "name": "note-decryption/compact-valid",
            "value": 1158138,
            "range": "± 20985",
            "unit": "ns/iter"
          },
          {
            "name": "compact-note-decryption/invalid",
            "value": 1095029440,
            "range": "± 3402109",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/valid/10",
            "value": 11665365,
            "range": "± 99704",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/invalid/10",
            "value": 1118170,
            "range": "± 9939",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-valid/10",
            "value": 11660343,
            "range": "± 422214",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-invalid/10",
            "value": 1084367,
            "range": "± 9329",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/valid/50",
            "value": 58271226,
            "range": "± 565519",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/invalid/50",
            "value": 5507704,
            "range": "± 53278",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-valid/50",
            "value": 58261723,
            "range": "± 568663",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-invalid/50",
            "value": 5343372,
            "range": "± 101080",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/valid/100",
            "value": 116493593,
            "range": "± 688151",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/invalid/100",
            "value": 11002373,
            "range": "± 136427",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-valid/100",
            "value": 116382015,
            "range": "± 809316",
            "unit": "ns/iter"
          },
          {
            "name": "batch-note-decryption/compact-invalid/100",
            "value": 10680987,
            "range": "± 88964",
            "unit": "ns/iter"
          },
          {
            "name": "orchard-k11/prove-one-action",
            "value": 3318214715,
            "range": "± 5456519",
            "unit": "ns/iter"
          },
          {
            "name": "derive_fvk",
            "value": 381710,
            "range": "± 25724",
            "unit": "ns/iter"
          },
          {
            "name": "default_address",
            "value": 406258,
            "range": "± 2912",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh",
            "value": 117144,
            "range": "± 7803",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/1",
            "value": 118098,
            "range": "± 1394",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/1",
            "value": 117814,
            "range": "± 571",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/2",
            "value": 236363,
            "range": "± 2913",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/2",
            "value": 227453,
            "range": "± 1584",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/4",
            "value": 471938,
            "range": "± 4547",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/4",
            "value": 446123,
            "range": "± 4297",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/8",
            "value": 947489,
            "range": "± 6952",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/8",
            "value": 883019,
            "range": "± 8024",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/16",
            "value": 1893027,
            "range": "± 18674",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/16",
            "value": 1760227,
            "range": "± 25509",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/32",
            "value": 3788341,
            "range": "± 12190",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/32",
            "value": 3511375,
            "range": "± 58622",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/64",
            "value": 7574518,
            "range": "± 129471",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/64",
            "value": 7026140,
            "range": "± 84458",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/128",
            "value": 15139460,
            "range": "± 193168",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/128",
            "value": 14019339,
            "range": "± 202173",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/256",
            "value": 30279766,
            "range": "± 265285",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/256",
            "value": 28025938,
            "range": "± 495856",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/scalar/512",
            "value": 60430592,
            "range": "± 717014",
            "unit": "ns/iter"
          },
          {
            "name": "merkle_crh_batch/batch/512",
            "value": 56229760,
            "range": "± 578180",
            "unit": "ns/iter"
          }
        ]
      }
    ]
  }
}