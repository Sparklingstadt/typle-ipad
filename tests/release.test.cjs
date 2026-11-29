const { test } = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const { marketingVersion, releaseTag, decide } = require('../scripts/ci/release.cjs')

// The rules of the release job (.github/workflows/ci.yml, scripts/ci/release.cjs).
const root = path.join(__dirname, '..')
const sha = 'a'.repeat(40)

test('the release is tagged with the version of project.yml', () => {
  const version = marketingVersion(fs.readFileSync(path.join(root, 'project.yml'), 'utf8'))
  assert.equal(releaseTag(version), `v${version}`)
  assert.equal(marketingVersion('settings:\n  base:\n    MARKETING_VERSION: "1.2.3"\n'), '1.2.3')
  assert.throws(() => marketingVersion('name: Typle\n'))
  for (const bad of ['1.2', '1.2.3-beta', '01.2.3', 'v1.2.3']) assert.throws(() => releaseTag(bad), bad)
})

test('a version is released once, and only on the commit its tag points at', () => {
  assert.deepEqual(decide({ release: null, tagSha: null, sha }), { publish: true, reason: 'a new version' })
  assert.equal(decide({ release: null, tagSha: sha, sha }).publish, true)
  assert.equal(decide({ release: { tag_name: 'v1.0.0' }, tagSha: 'b'.repeat(40), sha }).publish, false)
  assert.throws(() => decide({ release: null, tagSha: 'b'.repeat(40), sha }), /bump MARKETING_VERSION/)
})

test('the workflow publishes only from main, after verify', () => {
  const workflow = fs.readFileSync(path.join(root, '.github/workflows/ci.yml'), 'utf8')
  const release = workflow.slice(workflow.indexOf('\n  release:'))
  assert.match(release, /needs: verify/)
  assert.match(release, /if: github\.event_name == 'push' && github\.ref == 'refs\/heads\/main'/)
  assert.match(release, /contents: write/)
  // Only the release job may write.
  assert.equal(workflow.match(/contents: write/g).length, 1)
})
