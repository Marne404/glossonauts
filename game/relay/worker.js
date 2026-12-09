// Glossonauts-Relay: ein Raum pro Code. Reicht Nachrichten weiter, speichert nichts.
import { DurableObject } from "cloudflare:workers";

const MAX_PLAYERS = 8;

export default {
  async fetch(request, env) {
    const match = new URL(request.url).pathname.match(/^\/room\/([A-Z2-9]{6})$/);
    if (!match) return new Response("Glossonauts relay", { status: 200 });
    if (request.headers.get("Upgrade") !== "websocket") return new Response("websocket only", { status: 426 });
    return env.ROOMS.get(env.ROOMS.idFromName(match[1])).fetch(request);
  },
};

export class Room extends DurableObject {
  async fetch(request) {
    const role = new URL(request.url).searchParams.get("role");
    const [client, server] = Object.values(new WebSocketPair());
    const peers = this.ctx.getWebSockets().map((ws) => ws.deserializeAttachment());
    const hasHost = peers.some((p) => p.id === 1);
    let reason = "";
    if (role === "host" && hasHost) reason = "taken";
    else if (role !== "host" && !hasHost) reason = "no room";
    else if (peers.length >= MAX_PLAYERS) reason = "full";
    if (reason) {
      server.accept();
      server.send(JSON.stringify({ type: "error", reason }));
      server.close(1000, reason);
    } else {
      const id = role === "host" ? 1 : Math.max(1, ...peers.map((p) => p.id)) + 1;
      this.ctx.acceptWebSocket(server);
      server.serializeAttachment({ id });
      server.send(JSON.stringify({ type: "welcome", id }));
    }
    return new Response(null, { status: 101, webSocket: client });
  }

  webSocketMessage(ws, text) {
    if (typeof text !== "string" || text.length > 65536) return;
    let msg;
    try { msg = JSON.parse(text); } catch { return; }
    const from = ws.deserializeAttachment().id;
    const out = JSON.stringify({ type: "msg", from, d: msg.d });
    for (const other of this.ctx.getWebSockets()) {
      const id = other.deserializeAttachment().id;
      if (other === ws) continue;
      // Schüler reden nur mit dem Host, nie direkt miteinander
      if (from !== 1 && id !== 1) continue;
      if (from === 1 && msg.to && msg.to !== id) continue;
      other.send(out);
    }
  }

  webSocketClose(ws) { this.leave(ws); }
  webSocketError(ws) { this.leave(ws); }

  leave(ws) {
    const { id } = ws.deserializeAttachment();
    for (const other of this.ctx.getWebSockets()) {
      if (other === ws) continue;
      try {
        if (id === 1) { other.send(JSON.stringify({ type: "error", reason: "host left" })); other.close(1000, "host left"); }
        else if (other.deserializeAttachment().id === 1) other.send(JSON.stringify({ type: "leave", id }));
      } catch {}
    }
    try { ws.close(1000, "bye"); } catch {}
  }
}
