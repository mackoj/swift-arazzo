# Test fixtures

- `ExtendedParametersExample.arazzo.yaml`, `FAPI-PAR.arazzo.yaml`, `LoginAndRetrievePets.arazzo.yaml`,
  `bnpl-arazzo.yaml`, `oauth.arazzo.yaml`, `pet-coupons.arazzo.yaml` are copied unmodified from
  [`examples/1.0.0`](https://github.com/OAI/Arazzo-Specification/tree/main/examples/1.0.0) of the
  OAI/Arazzo-Specification repository, licensed under the Apache License 2.0.
- `pet-purchase-spec-example-1.1.arazzo.yaml` is the "Arazzo Specification Object Example" from
  [Arazzo 1.1.0](https://github.com/OAI/Arazzo-Specification/blob/main/versions/1.1.0.md), unmodified
  (Apache License 2.0).
- `async-order-1.1.arazzo.yaml` was written for this package and exercises every Arazzo 1.1 feature.
- `support-matrix-1.0.arazzo.yaml` was written for this package and uses every runtime expression source, reference
  and criterion type that Arazzo 1.0 and 1.1 share, one per row of the README's support table.
- `adopt-pet.arazzo.yaml` and `adopt-pet.arazzo.json` were written for this package: one workflow, in which a step's
  output feeds the next step's input, in both formats. `ParityTests` builds it a third time with `ArazzoKitBuilder`.
- `schema-tests/pass/` and `schema-tests/fail/` are the Arazzo 1.1 JSON Schema's test suite, copied unmodified from
  [`tests/schema`](https://github.com/OAI/Arazzo-Specification/tree/22be335abb8b70f33ac328290adf52edeef8739e/tests/schema) of the
  OAI/Arazzo-Specification repository at commit `22be335abb8b` on `v1.1-dev` (Apache License 2.0): 44 documents the
  schema accepts and 30 it rejects. `SchemaSuiteTests` checks ArazzoKit against each one and lists every difference
  with its reason.
