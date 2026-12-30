# Concourse's git resource, patched so a get with sparse_paths downloads
# only the files it checks out. The pipeline passes upstream's release image
# as base (ci/pipeline.yml).
#
# Each patch ends with a grep, so a new upstream release that changes the
# line fails the build instead of shipping unpatched.
ARG base
FROM ${base}

# A sparse get clones with --filter=blob:none, so git fetches file contents
# only for the paths it checks out. Upstream downloads every file at the
# commit and only limits what it writes to the working tree.
RUN sed -i 's|nocheckoutflag=" --no-checkout"|nocheckoutflag=" --no-checkout --filter=blob:none"|' \
      /opt/resource/in_commits.sh \
 && grep -q -- 'nocheckoutflag=" --no-checkout --filter=blob:none"' /opt/resource/in_commits.sh

# Deepening a shallow clone probes for $ref~depth with a checkout. In a
# partial clone a missing commit is fetched on demand rather than failing,
# which pulls the branch's whole history of commits and trees, so the probe
# asks only whether the commit is already here.
RUN sed -i 's|^while ! git checkout -f -q "\$ref~\$depth_from_ref" &>/dev/null; do$|while ! GIT_NO_LAZY_FETCH=1 git rev-parse -q --verify "$ref~$depth_from_ref^{commit}" >/dev/null; do|' \
      /opt/resource/deepen_shallow_clone_until_ref_is_found_then_check_out \
 && grep -q -- 'GIT_NO_LAZY_FETCH=1 git rev-parse' /opt/resource/deepen_shallow_clone_until_ref_is_found_then_check_out
