// The release steps of the CI workflow (.github/workflows/ci.yml), run on a push to main with the workflow's
// GITHUB_TOKEN through gh:
//
//   plan     whether v<MARKETING_VERSION of project.yml> needs a GitHub Release (writes publish and tag to GITHUB_OUTPUT)
//   publish  creates that Release on the verified commit, with the given files (the Mac app)
//
// A version that already has a Release is left alone: pull requests that do not change the version (fixes, docs)
// release nothing. Both steps stop when main has moved on, so an older run never releases. A tag is never moved.
const assert = require('node:assert/strict')
const { execFileSync } = require('node:child_process')
const { appendFileSync, readFileSync } = require('node:fs')
const path = require('node:path')

/** The app's version, MARKETING_VERSION in project.yml. */
function marketingVersion(projectYml) {
  const match = projectYml.match(/^\s*MARKETING_VERSION:\s*"?([^"\s]+)"?\s*$/m)
  assert.ok(match, 'project.yml has no MARKETING_VERSION')
  return match[1]
}

function releaseTag(version) {
  assert.match(version, /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$/, 'MARKETING_VERSION must be a stable X.Y.Z version')
  return `v${version}`
}

/**
 * What to do for the tag: `release` is the GitHub Release with that tag or null, `tagSha` the commit the tag points at
 * or null. A Release that exists means nothing to do; a tag without a Release is used only on the verified commit.
 */
function decide({ release, tagSha, sha }) {
  if (release) return { publish: false, reason: `${release.tag_name} is already released` }
  if (tagSha && tagSha !== sha) {
    throw new Error(`The tag points at ${tagSha}, not ${sha}: bump MARKETING_VERSION in project.yml (a tag is never moved)`)
  }
  return { publish: true, reason: tagSha ? 'the tag exists on this commit without a Release' : 'a new version' }
}

function run(mode, files) {
  const repository = process.env.GITHUB_REPOSITORY
  const sha = process.env.GITHUB_SHA
  assert.match(repository || '', /^[\w.-]+\/[\w.-]+$/)
  assert.match(sha || '', /^[a-f0-9]{40}$/)
  const command = (bin, args) => execFileSync(bin, args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim()
  const gh = (...args) => command('gh', args)
  const api = route => JSON.parse(gh('api', `repos/${repository}/${route}`))
  const pages = route => JSON.parse(gh('api', '--paginate', '--slurp', `repos/${repository}/${route}`)).flat()
  const assertCurrent = () => assert.equal(api('git/ref/heads/main').object.sha, sha,
    'main has moved on: an older run does not release')
  assert.equal(command('git', ['rev-parse', 'HEAD']), sha, 'Checkout must match the verified push SHA')
  assertCurrent()

  const tag = releaseTag(marketingVersion(readFileSync(path.join(__dirname, '../../project.yml'), 'utf8')))
  // Annotated tags are followed to their commit; target_commitish alone is not trusted.
  const resolveTag = () => {
    if (!pages('tags?per_page=100').some(item => item.name === tag)) return null
    let object = api(`git/ref/tags/${tag}`).object
    for (let depth = 0; object.type === 'tag' && depth < 8; depth++) object = api(`git/tags/${object.sha}`).object
    assert.equal(object.type, 'commit', 'Tag does not resolve to a commit')
    return object.sha
  }
  const release = pages('releases?per_page=100').find(item => item.tag_name === tag) ?? null
  const plan = decide({ release, tagSha: resolveTag(), sha })

  if (mode === 'plan') {
    appendFileSync(process.env.GITHUB_OUTPUT, `publish=${plan.publish}\ntag=${tag}\n`)
    appendFileSync(process.env.GITHUB_STEP_SUMMARY, `${tag}: ${plan.publish ? 'releasing' : 'nothing to release'} (${plan.reason})\n`)
    console.log(`${tag}: ${plan.reason}`)
    return
  }
  assert.equal(mode, 'publish', 'Unknown release operation')
  assert.ok(plan.publish, `${tag}: ${plan.reason}`)
  assert.ok(files.length > 0, 'Give the files to attach')
  assertCurrent()
  gh('release', 'create', tag, '--repo', repository, '--target', sha, '--title', tag, '--generate-notes', '--latest', ...files)
  const created = api(`releases/tags/${tag}`)
  assert.equal(created.draft, false, 'Release must be published')
  assert.equal(resolveTag(), sha, 'Release tag must point at the verified commit')
  appendFileSync(process.env.GITHUB_STEP_SUMMARY, `Release: ${created.html_url}\n\nVerified commit: ${sha}\n`)
  console.log(`Released ${tag} at ${sha}: ${created.html_url}`)
}

module.exports = { marketingVersion, releaseTag, decide }
if (require.main === module) run(process.argv[2], process.argv.slice(3))
