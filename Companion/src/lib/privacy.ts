/** Embedded demos open their own site's policy, including in local previews. */
export const privacyURL =
  import.meta.env.MODE === 'website'
    ? '../go/privacy'
    : 'https://gpeeks.app/go/privacy';
