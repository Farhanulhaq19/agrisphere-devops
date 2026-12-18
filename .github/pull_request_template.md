## What changed

<!-- One or two sentences. Link the issue if there is one. -->

## How it was checked

- [ ] `npm run lint` and `npm test` in `src/backend`
- [ ] `dart analyze lib test` and `flutter test` in `src`
- [ ] the pipeline checks on this pull request are green (lint, unit tests, Docker build, vulnerability scan)
- [ ] no secrets, `.env` files, keys, uploads or build output are added

## Release

- [ ] this pull request changes `src/backend/config/version.js` (the version shown on the site and on `/health`)

After the merge, the pipeline pushes the images and rolls them out to the cluster without any manual step.
