#!/usr/bin/env node

import { timingSafeEqual } from "node:crypto";
import { readFileSync } from "node:fs";
import http from "node:http";
import net from "node:net";

const LISTEN_HOST = process.env.DSH_PROXY_HOST ?? "0.0.0.0";
const LISTEN_PORT = Number(process.env.DSH_PROXY_PORT ?? "3080");
const TARGET_HOST = process.env.DSH_TARGET_HOST ?? "127.0.0.1";
const TARGET_PORT = Number(process.env.DSH_TARGET_PORT ?? "3081");
// 设为 1 时关闭 Basic Auth 校验（免密入口）
const NO_AUTH = process.env.DSH_PROXY_NO_AUTH === "1"
  || process.env.DSH_PROXY_NO_AUTH === "true";
const USERNAME = process.env.DSH_WEB_USERNAME ?? "dsh";
const PASSWORD_FILE = process.env.DSH_WEB_PASSWORD_FILE
  ?? new URL("./.dsh-web-password", import.meta.url);
const PASSWORD = NO_AUTH ? "" : readFileSync(PASSWORD_FILE, "utf8").trim();

function equalSecret(actual, expected) {
  const left = Buffer.from(actual);
  const right = Buffer.from(expected);
  return left.length === right.length && timingSafeEqual(left, right);
}

function authorized(request) {
  const header = request.headers.authorization ?? "";
  if (!header.startsWith("Basic ")) return false;

  try {
    const decoded = Buffer.from(header.slice(6), "base64").toString("utf8");
    const separator = decoded.indexOf(":");
    if (separator < 0) return false;
    return equalSecret(decoded.slice(0, separator), USERNAME)
      && equalSecret(decoded.slice(separator + 1), PASSWORD);
  } catch {
    return false;
  }
}

function reject(responseOrSocket) {
  const message = "需要登录后才能访问 DSH Web。";
  const headers = [
    "HTTP/1.1 401 Unauthorized",
    "WWW-Authenticate: Basic realm=\"DSH Web\", charset=\"UTF-8\"",
    "Content-Type: text/plain; charset=utf-8",
    "Cache-Control: no-store",
    "Content-Length: " + Buffer.byteLength(message),
    "Connection: close",
    "",
    message,
  ].join("\r\n");

  if (typeof responseOrSocket.writeHead === "function") {
    responseOrSocket.writeHead(401, {
      "WWW-Authenticate": "Basic realm=\"DSH Web\", charset=\"UTF-8\"",
      "Content-Type": "text/plain; charset=utf-8",
      "Cache-Control": "no-store",
      "Content-Length": Buffer.byteLength(message),
    });
    responseOrSocket.end(message);
  } else {
    responseOrSocket.end(headers);
  }
}

function isConnectionClient(pathname) {
  return pathname.split("?", 1)[0]
    === "/plugins/@deepseek-ai/dsh-client-connection/client.js";
}

function targetHeaders(source, patchConnectionClient = false) {
  const headers = { ...source };
  headers.host = TARGET_HOST + ":" + TARGET_PORT;
  if (headers.origin) headers.origin = "http://" + TARGET_HOST + ":" + TARGET_PORT;
  if (headers.referer) headers.referer = "http://" + TARGET_HOST + ":" + TARGET_PORT + "/";
  if (patchConnectionClient) headers["accept-encoding"] = "identity";
  delete headers["x-forwarded-host"];
  delete headers["x-forwarded-proto"];
  delete headers["x-forwarded-for"];
  delete headers["proxy-connection"];
  return headers;
}

const server = http.createServer((request, response) => {
  if (!NO_AUTH && !authorized(request)) {
    reject(response);
    return;
  }

  const patchConnectionClient = isConnectionClient(request.url);
  const upstream = http.request({
    host: TARGET_HOST,
    port: TARGET_PORT,
    method: request.method,
    path: request.url,
    headers: targetHeaders(request.headers, patchConnectionClient),
  }, (upstreamResponse) => {
    if (!patchConnectionClient || upstreamResponse.statusCode !== 200) {
      response.writeHead(upstreamResponse.statusCode ?? 502, upstreamResponse.headers);
      upstreamResponse.pipe(response);
      return;
    }

    const chunks = [];
    upstreamResponse.on("data", (chunk) => chunks.push(chunk));
    upstreamResponse.on("end", () => {
      const marker = "isLoopback: pageLocation === void 0 || isLoopbackHostname(pageLocation.hostname),";
      const original = Buffer.concat(chunks).toString("utf8");
      const patched = original.replace(marker, "isLoopback: true,");
      const body = Buffer.from(patched, "utf8");
      const headers = { ...upstreamResponse.headers };
      delete headers["content-encoding"];
      delete headers["transfer-encoding"];
      headers["content-length"] = String(body.length);
      headers["cache-control"] = "no-store";
      headers["x-dsh-proxy-loopback"] = patched === original ? "marker-missing" : "enabled";
      response.writeHead(upstreamResponse.statusCode ?? 200, headers);
      response.end(body);
    });
  });

  upstream.on("error", (error) => {
    if (!response.headersSent) response.writeHead(502, { "Content-Type": "text/plain; charset=utf-8" });
    response.end("DSH 暂时无法连接：" + error.message);
  });

  request.pipe(upstream);
});

server.on("upgrade", (request, socket, head) => {
  if (!NO_AUTH && !authorized(request)) {
    reject(socket);
    return;
  }

  const upstream = net.connect(TARGET_PORT, TARGET_HOST, () => {
    const lines = [request.method + " " + request.url + " HTTP/1.1"];
    for (const [name, value] of Object.entries(targetHeaders(request.headers))) {
      if (Array.isArray(value)) {
        for (const item of value) lines.push(name + ": " + item);
      } else if (value !== undefined) {
        lines.push(name + ": " + value);
      }
    }
    upstream.write(lines.join("\r\n") + "\r\n\r\n");
    if (head.length) upstream.write(head);
    socket.pipe(upstream).pipe(socket);
  });

  upstream.on("error", () => socket.destroy());
  socket.on("error", () => upstream.destroy());
});

server.listen(LISTEN_PORT, LISTEN_HOST, () => {
  console.log(`Authenticated DSH proxy: http://${LISTEN_HOST}:${LISTEN_PORT}${NO_AUTH ? "（免密模式，已关闭密码验证）" : ""}`);
});
