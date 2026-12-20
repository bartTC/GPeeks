// Whether this build is a preview: Workers Builds names the branch it builds in WORKERS_CI_BRANCH,
// and only branches preview/* are built as previews. Production (deploy/production) and a build
// on the Mac are not, so what a preview adds never reaches gpeeks.app by a missing setting.
export const preview = process.env.WORKERS_CI_BRANCH?.startsWith('preview/') ?? false;
