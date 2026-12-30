# git-resource

[Concourse's git resource](https://github.com/concourse/git-resource),
patched so a `get` with `sparse_paths` downloads only the files it checks
out. Published to `registry.shortrib.dev/concourse/git-resource` with the
same version tags as upstream.

Upstream's `sparse_paths` limits the working tree, not the download: `get`
clones every file at the commit into `.git` and then checks out the sparse
paths. Against a large private repository, that puts the whole tree on the
worker. With this image, a sparse `get` makes a blobless clone, so the only
file contents on the worker are the ones under `sparse_paths`. A `get`
without `sparse_paths` is unchanged.

The [Dockerfile](Dockerfile) applies two patches to upstream's release
image:

- a sparse `get` clones with `--filter=blob:none`
- deepening a shallow clone to reach an older version checks whether a
  commit is present instead of checking it out, so git doesn't fetch the
  branch's whole history on demand

[ci/test-get.sh](ci/test-get.sh) checks both against a public repository,
inside the built image, before the pipeline publishes it.

## Using it

Declare it as a resource type that replaces `git` in the pipeline. Pulling
from `registry.shortrib.dev` needs a grant for the pipeline in zot's
configuration (lab.shortrib.net-clusters, `zot-config.yaml`) and an
`idtoken` var source:

```yaml
var_sources:
  - name: zot
    type: idtoken
    config:
      audience: [registry.shortrib.dev]
      subject_scope: pipeline

resource_types:
  - name: git
    type: registry-image
    source:
      repository: registry.shortrib.dev/concourse/git-resource
      tag: "1"
      username: concourse
      password: ((zot:token))
```

Then give the resource `sparse_paths` and its `get` a `depth`:

```yaml
resources:
  - name: repo
    type: git
    source:
      uri: git@github.com:example/monorepo.git
      branch: main
      paths: [apps/thing]
      sparse_paths: [/apps/thing]

jobs:
  - name: build
    plan:
      - get: repo
        params: {depth: 1}
```
