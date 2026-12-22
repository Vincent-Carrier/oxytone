// typescript-eslint needs the TypeScript 6 compiler API, which TypeScript 7 does
// not ship, so it gets its own copy instead of the project's as a peer.
function readPackage(pkg) {
	if (/^(typescript-eslint|@typescript-eslint\/.+|ts-api-utils)$/.test(pkg.name)) {
		if (pkg.peerDependencies?.typescript) {
			delete pkg.peerDependencies.typescript
			pkg.dependencies = { ...pkg.dependencies, typescript: '^6.0.3' }
		}
	}
	return pkg
}

module.exports = { hooks: { readPackage } }
