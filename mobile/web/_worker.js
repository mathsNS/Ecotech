const PROXY_PREFIXES = [
  "/api/",
  "/health",
  "/termos",
  "/privacidade",
  "/excluir-conta",
];

function isProxyPath(pathname) {
  return PROXY_PREFIXES.some(
    (prefix) =>
      pathname === prefix ||
      (prefix.endsWith("/") ? pathname.startsWith(prefix) : pathname.startsWith(`${prefix}/`))
  );
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    if (isProxyPath(url.pathname)) {
      const origin = String(env.API_ORIGIN || "").trim().replace(/\/+$/, "");
      if (!origin) {
        return new Response(
          JSON.stringify({
            erro: "API_ORIGIN nao configurado no projeto Cloudflare Pages.",
          }),
          {
            status: 503,
            headers: { "content-type": "application/json; charset=utf-8" },
          }
        );
      }

      const targetUrl = `${origin}${url.pathname}${url.search}`;
      const headers = new Headers(request.headers);
      headers.delete("host");
      headers.set("x-forwarded-host", url.host);
      headers.set("x-forwarded-proto", "https");

      const init = {
        method: request.method,
        headers,
        redirect: "manual",
      };
      if (request.method !== "GET" && request.method !== "HEAD") {
        init.body = request.body;
      }

      try {
        const upstream = await fetch(targetUrl, init);
        const respHeaders = new Headers(upstream.headers);
        respHeaders.set("x-ecotech-edge", "cloudflare-pages");
        return new Response(upstream.body, {
          status: upstream.status,
          statusText: upstream.statusText,
          headers: respHeaders,
        });
      } catch (_err) {
        return new Response(
          JSON.stringify({
            erro: "Servidor EcoTech temporariamente indisponivel.",
          }),
          {
            status: 502,
            headers: { "content-type": "application/json; charset=utf-8" },
          }
        );
      }
    }

    const assetResponse = await env.ASSETS.fetch(request);
    if (
      assetResponse.status === 404 &&
      request.method === "GET" &&
      !url.pathname.includes(".")
    ) {
      return env.ASSETS.fetch(new Request(new URL("/index.html", url), request));
    }
    return assetResponse;
  },
};
