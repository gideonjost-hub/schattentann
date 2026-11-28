// Kleiner Bun-Server: bündelt index.html + alle Module automatisch.
import index from "./index.html";

const port = Number(process.env.PORT ?? 3000);

const server = Bun.serve({
  port,
  routes: { "/": index },
  development: process.env.NODE_ENV !== "production",
});

console.log(`Schattentann laeuft auf ${server.url}`);
