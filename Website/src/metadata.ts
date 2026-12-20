import icon from './assets/app-icon.png';
import { product, requirement, sections } from './site';

type Article = { title: string; description: string };
export type Page = 'home' | keyof typeof sections | Article;

// Use the same identifiers when a page refers to the website or the app.
export function metadata(page: Page, canonical: URL) {
  const home = new URL(import.meta.env.BASE_URL, canonical);
  const siteID = new URL('#website', home).href;
  const appID = new URL('#app', home).href;
  const image = new URL(icon.src, canonical).href;
  const article = typeof page === 'object';
  const details = article ? page : page === 'home' ? product : sections[page];
  const name = 'title' in details ? details.title : product.name;
  const title = page === 'home' ? name : `${name} · ${product.name}`;
  const { description } = details;
  if (!name?.trim() || !description?.trim()) throw new Error(`Missing metadata for ${canonical}`);

  const graph = page === 'home' ? [
    {
      '@type': 'WebSite', '@id': siteID, name, url: home.href,
      description, mainEntity: { '@id': appID },
    },
    {
      '@type': 'SoftwareApplication', '@id': appID, name, description,
      url: home.href, image, operatingSystem: requirement,
      applicationCategory: product.category, isAccessibleForFree: product.isFree,
      sameAs: product.repository,
    },
  ] : [{
    '@type': article ? 'TechArticle' : page === 'docs' ? 'CollectionPage' : 'WebPage',
    url: canonical.href, name, description,
    ...(article && { headline: name }),
    isPartOf: { '@id': siteID }, about: { '@id': appID },
  }];

  return {
    title, description,
    openGraph: {
      'og:title': title,
      'og:description': description,
      'og:type': article ? 'article' : 'website',
      'og:url': canonical.href,
      'og:site_name': product.name,
      'og:image': image,
      'og:image:alt': `${product.name} app icon`,
    },
    // Article text may contain literal HTML, including a closing script tag.
    jsonLD: JSON.stringify({ '@context': 'https://schema.org', '@graph': graph }).replaceAll('<', '\\u003c'),
  };
}
