import { releases } from './releases';
import { sourceURL } from './site';

// One snapshot for the download page, update check and embedded history.
export const published = releases(sourceURL).catch((error) => {
	console.warn(
		'Using the GitHub releases link instead of the release list.',
		error,
	);
	return [];
});
