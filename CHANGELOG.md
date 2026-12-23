# Changelog

## [1.3.0](https://github.com/CDLUC3/FAIRStation/compare/v1.2.0...v1.3.0) (2026-12-23)


### Features

* **matching:** discover works by station and research activity ([#153](https://github.com/CDLUC3/FAIRStation/issues/153)) ([68ee07d](https://github.com/CDLUC3/FAIRStation/commit/68ee07d43c598449467ce30a1303d2bd1ce41eba))
* **matching:** save discoveries and deduplicate outputs ([#152](https://github.com/CDLUC3/FAIRStation/issues/152)) ([c2997d6](https://github.com/CDLUC3/FAIRStation/commit/c2997d6e63105a4978b1c3b106b2cf185093bf06))
* **matching:** score candidates and filter the review queue ([#154](https://github.com/CDLUC3/FAIRStation/issues/154)) ([ca46467](https://github.com/CDLUC3/FAIRStation/commit/ca4646711263f897d48235018417822f58cba8a9))
* **matching:** store discoveries separately from candidate reviews ([#151](https://github.com/CDLUC3/FAIRStation/issues/151)) ([d4f3a42](https://github.com/CDLUC3/FAIRStation/commit/d4f3a42419fcafe787db71c5a10637686caf8184))


### Documentation

* keep the README focused on getting started ([#159](https://github.com/CDLUC3/FAIRStation/issues/159)) ([89e0e46](https://github.com/CDLUC3/FAIRStation/commit/89e0e461e2697603f66d18bbd2215286b839d48f))
* remove the Honeybadger and station PR prompts ([#161](https://github.com/CDLUC3/FAIRStation/issues/161)) ([a104ab7](https://github.com/CDLUC3/FAIRStation/commit/a104ab74691695ad5479aa9245ecaab8fde2a836))

## [1.2.0](https://github.com/CDLUC3/FAIRStation/compare/v1.1.0...v1.2.0) (2026-12-16)


### Features

* **matching:** boost works with two team authors ([#128](https://github.com/CDLUC3/FAIRStation/issues/128)) ([36e0123](https://github.com/CDLUC3/FAIRStation/commit/36e0123f39d446c14a29995e9533bb7fb7befa42))
* **matching:** build an activity works query ([#123](https://github.com/CDLUC3/FAIRStation/issues/123)) ([1f42b0e](https://github.com/CDLUC3/FAIRStation/commit/1f42b0e28d8160710d8404ee871bf6f82bff6c82))
* **matching:** match authors by given name and surname ([#127](https://github.com/CDLUC3/FAIRStation/issues/127)) ([6f6fa8a](https://github.com/CDLUC3/FAIRStation/commit/6f6fa8a820a69084baca00fe144a11e2fe1487aa))
* **matching:** preview activity hits from OpenSearch ([#124](https://github.com/CDLUC3/FAIRStation/issues/124)) ([e7e1d6c](https://github.com/CDLUC3/FAIRStation/commit/e7e1d6c3d6f286736dfd67360123fcd41cad3ade))
* **matching:** preview OpenAlex leads for one station ([#105](https://github.com/CDLUC3/FAIRStation/issues/105)) ([56ec71d](https://github.com/CDLUC3/FAIRStation/commit/56ec71dcf51637a6e12b59cf80dcc85c3d8b7346))
* **matching:** rank eligible works by activity topic ([#129](https://github.com/CDLUC3/FAIRStation/issues/129)) ([441a4c4](https://github.com/CDLUC3/FAIRStation/commit/441a4c47c6803a3b042e495fc6d1bb4baa83fbdd))
* **matching:** save new leads for station review ([#107](https://github.com/CDLUC3/FAIRStation/issues/107)) ([a68b413](https://github.com/CDLUC3/FAIRStation/commit/a68b413c41cd12824d36e479afbe9547218d1920))
* **rams:** pace requests and retry rate limits ([#113](https://github.com/CDLUC3/FAIRStation/issues/113)) ([3d5a81e](https://github.com/CDLUC3/FAIRStation/commit/3d5a81e66337d29f57c25c5e637e84f763a8bd19))


### Bug Fixes

* **deps:** update websocket-driver to 0.9.2 ([#120](https://github.com/CDLUC3/FAIRStation/issues/120)) ([03edb34](https://github.com/CDLUC3/FAIRStation/commit/03edb34bf73b2a200a621f67f4a7c386c9915c37))
* **rams:** continue reserve sync after project detail 404s ([#126](https://github.com/CDLUC3/FAIRStation/issues/126)) ([d7ca0c8](https://github.com/CDLUC3/FAIRStation/commit/d7ca0c86eabc6fbc822091bb8747d0463cd320fe))
* **rams:** skip duplicate ORCID assignments during imports ([#132](https://github.com/CDLUC3/FAIRStation/issues/132)) ([879545e](https://github.com/CDLUC3/FAIRStation/commit/879545ee95986cfeb4a91747eb161450c40075fb))


### Documentation

* streamline local development setup ([#112](https://github.com/CDLUC3/FAIRStation/issues/112)) ([dcb0f41](https://github.com/CDLUC3/FAIRStation/commit/dcb0f41e28cc8f6a02a154406a982d14985f4d67))


### Miscellaneous

* **deps:** update Rack to 3.2.9 ([#114](https://github.com/CDLUC3/FAIRStation/issues/114)) ([326d142](https://github.com/CDLUC3/FAIRStation/commit/326d142ec21fc2bc64c962db062c74ef67737c18))
* **matching:** retire direct OpenAlex station search ([#133](https://github.com/CDLUC3/FAIRStation/issues/133)) ([3c3855b](https://github.com/CDLUC3/FAIRStation/commit/3c3855b1574e56c6b2a8c97aa9bda28845a2cedd))
* **test:** limit Rails test blocks to ten lines ([#130](https://github.com/CDLUC3/FAIRStation/issues/130)) ([d6c0b30](https://github.com/CDLUC3/FAIRStation/commit/d6c0b302266e38077d5c61756c08819e16c02738))

## [1.1.0](https://github.com/CDLUC3/FAIRStation/compare/v1.0.0...v1.1.0) (2026-12-03)


### Features

* add outputs and candidate match models ([#94](https://github.com/CDLUC3/FAIRStation/issues/94)) ([bb47214](https://github.com/CDLUC3/FAIRStation/commit/bb472140f04fce71c6ec6bb8d51a101bac760e1a))
* add ResearchActivity, Person, and ActivityPerson models ([#69](https://github.com/CDLUC3/FAIRStation/issues/69)) ([e85bce6](https://github.com/CDLUC3/FAIRStation/commit/e85bce6e4d36ac6c91e28e62aabfcb51030b7124))
* add Station model and Quail Ridge seed ([#66](https://github.com/CDLUC3/FAIRStation/issues/66)) ([47d0ad8](https://github.com/CDLUC3/FAIRStation/commit/47d0ad895ad8fc111a4e486426197e8516fcab7b))
* **import:** import a Zotero library for a station ([#101](https://github.com/CDLUC3/FAIRStation/issues/101)) ([cae167d](https://github.com/CDLUC3/FAIRStation/commit/cae167d3e7039d1f2a17baf4b08753f6816e81a5))
* **imports:** define source inputs and RAMS translation ([#73](https://github.com/CDLUC3/FAIRStation/issues/73)) ([96a1670](https://github.com/CDLUC3/FAIRStation/commit/96a16706e31276cb6ad8f226517fbcd20974e58d))
* **import:** seed Quail Ridge from its curated Zotero library ([#99](https://github.com/CDLUC3/FAIRStation/issues/99)) ([9a0aeb2](https://github.com/CDLUC3/FAIRStation/commit/9a0aeb2e638e7adc9e56df7d8b970866b39d4645))
* **imports:** persist batches with explicit identity policy ([#80](https://github.com/CDLUC3/FAIRStation/issues/80)) ([ee89cfe](https://github.com/CDLUC3/FAIRStation/commit/ee89cfe72fd777dbb6580b9c565aa768ada69e81))
* **rams:** add development import and local source archive ([#81](https://github.com/CDLUC3/FAIRStation/issues/81)) ([28c4287](https://github.com/CDLUC3/FAIRStation/commit/28c4287e4e569b982eef91b25aa2852c48e1175e))
* **rams:** add paginated read-only API client ([#72](https://github.com/CDLUC3/FAIRStation/issues/72)) ([eba0a27](https://github.com/CDLUC3/FAIRStation/commit/eba0a27ec510a0101fef7a900cbf4bcb725bb2dd))
* **rams:** import project owners and applicants as roles ([#92](https://github.com/CDLUC3/FAIRStation/issues/92)) ([512dce3](https://github.com/CDLUC3/FAIRStation/commit/512dce3063235266d8475fa8523caf1bc650515c))
* **rams:** preserve project member affiliations ([#88](https://github.com/CDLUC3/FAIRStation/issues/88)) ([1883c9f](https://github.com/CDLUC3/FAIRStation/commit/1883c9f88c43dd59cec50c1ff7a4b0969046cb22))
* **zotero:** read public group libraries ([#100](https://github.com/CDLUC3/FAIRStation/issues/100)) ([7b4d2eb](https://github.com/CDLUC3/FAIRStation/commit/7b4d2eb0ebc3d605be36fb09126aad3c8c882cd4))


### Bug Fixes

* **deps:** update websocket-driver past security advisory ([#98](https://github.com/CDLUC3/FAIRStation/issues/98)) ([baac438](https://github.com/CDLUC3/FAIRStation/commit/baac43898b77f0282e7fa1a4417c02801784c73d))


### Documentation

* **imports:** visualize reserve-based import flow ([#86](https://github.com/CDLUC3/FAIRStation/issues/86)) ([af1bcf4](https://github.com/CDLUC3/FAIRStation/commit/af1bcf43c29425aab8f3880624554b9529721713))
* improve the pull request template ([#75](https://github.com/CDLUC3/FAIRStation/issues/75)) ([bd9952c](https://github.com/CDLUC3/FAIRStation/commit/bd9952ce6e3fa01e95eee83e804afdbbae036fec))


### Miscellaneous

* **credentials:** add database password ([#111](https://github.com/CDLUC3/FAIRStation/issues/111)) ([2ed2593](https://github.com/CDLUC3/FAIRStation/commit/2ed25930bfd7d000f9045a557b76a35dd730724a))
* **rubocop:** set method and class length limits ([#90](https://github.com/CDLUC3/FAIRStation/issues/90)) ([6e4e6a4](https://github.com/CDLUC3/FAIRStation/commit/6e4e6a49b2885d98ef2ece5a9b805fb0b6f6c385))


### Code Refactoring

* **imports:** group import code by feature ([#109](https://github.com/CDLUC3/FAIRStation/issues/109)) ([12545e8](https://github.com/CDLUC3/FAIRStation/commit/12545e88c8de8521aec240644adf7645ba407649))
* **imports:** simplify import code and split tests ([#91](https://github.com/CDLUC3/FAIRStation/issues/91)) ([bb40b28](https://github.com/CDLUC3/FAIRStation/commit/bb40b28405920feaf90d9c19312d45fc7cb7d9e0))

## 1.0.0 (2026-11-05)


### Features

* add the development and release workflow ([285243d](https://github.com/CDLUC3/FAIRStation/commit/285243db6516d833c21623d7876560f6b5712c4a))
* add the release workflow and secrets policy ([3a7f5e3](https://github.com/CDLUC3/FAIRStation/commit/3a7f5e3f9f4b76ae6232e06ed447001cd6e8b490))
* **observability:** report production exceptions with Honeybadger ([#59](https://github.com/CDLUC3/FAIRStation/issues/59)) ([707c43e](https://github.com/CDLUC3/FAIRStation/commit/707c43e0f37ba89522446948e05ded848d7e7231))


### Documentation

* keep only the master key in deployment ([f3cc080](https://github.com/CDLUC3/FAIRStation/commit/f3cc0809261f5cda8af62cfc23fe19e464c8ceb9))
* keep release token out of Rails credentials ([0dc5805](https://github.com/CDLUC3/FAIRStation/commit/0dc58056fb3e58ee16ae8d7e18ce72b074cd29a3))
* make the first promotion a merge commit ([e7e2aca](https://github.com/CDLUC3/FAIRStation/commit/e7e2aca43748586839ab1d4f5802c9c806314664))
* note the hotfix path in the release runbook ([b41e9b3](https://github.com/CDLUC3/FAIRStation/commit/b41e9b3679864d02678758a9570146ad6062e72e))


### Miscellaneous

* centralize application secrets in Rails credentials ([72d2d46](https://github.com/CDLUC3/FAIRStation/commit/72d2d466b39ca3bb406087d57c06f31141449f27))
* update security dependencies ([#67](https://github.com/CDLUC3/FAIRStation/issues/67)) ([e66be05](https://github.com/CDLUC3/FAIRStation/commit/e66be05fcacfe256257839d9f804d06b51033eca))
