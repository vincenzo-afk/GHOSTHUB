# Website

`website/` is a static site with a working inbox. It has no build step, dependencies or server.

| File | Purpose |
|---|---|
| `index.html`, `app.js`, `styles.css` | Home page and inbox |
| `privacy.html`, `404.html` | Privacy and not found pages |
| `manifest.webmanifest` | Lets visitors install the site as an app |
| `vercel.json`, `_headers` | Security headers for Vercel, and for Netlify and Cloudflare Pages |

## Host it

- **Vercel:** import the repository, choose **Other** as the framework and set the root directory to `website`.
- **Netlify:** set the base and publish directory to `website` and leave the build command empty.
- **Cloudflare Pages:** set the build output directory to `website` and leave the build command empty.
- **Any other host:** upload the contents of `website/`. Serve it over HTTPS, which copying and notifications need. Add the headers from `_headers` if the host allows it.

The site expects to live at the root of a domain. Under a subpath only the links in `404.html` need changing.

## Run it locally

```bash
python -m http.server 8000 --directory website
```

Then open <http://localhost:8000>.

## Good to know

- The browser talks to the fallback mail service directly. The primary service refuses requests from web pages.
- The download button points at the latest GitHub release, so it does not work before the first release exists.
- The page's content security policy lists every host it may contact. Extend it when you add one, for example for analytics.
- Visitors can return to their last 5 addresses, which stay in their browsers. If you add analytics or other services, update `privacy.html`.
