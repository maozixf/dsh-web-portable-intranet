#!/usr/bin/env node

import { readFile } from "node:fs/promises";

const base = "http://127.0.0.1:3080";
// 与 dsh-auth-proxy.mjs 保持一致：DSH_PROXY_NO_AUTH=1 时免密
const noAuth = process.env.DSH_PROXY_NO_AUTH === "1"
  || process.env.DSH_PROXY_NO_AUTH === "true";
const passwordFile = process.env.DSH_WEB_PASSWORD_FILE
  ?? new URL("./.dsh-web-password", import.meta.url);
const password = (await readFile(passwordFile, "utf8")).trim();
const authorization = "Basic " + Buffer.from("dsh:" + password).toString("base64");

const unauthenticated = await fetch(base, { redirect: "manual" });
if (noAuth) {
  if (!unauthenticated.ok) {
    throw new Error(`免密入口检查失败：预期可直接访问，实际 HTTP ${unauthenticated.status}`);
  }
} else if (unauthenticated.status !== 401) {
  throw new Error(`认证检查失败：预期 401，实际 ${unauthenticated.status}`);
}

const root = await fetch(base, { headers: { authorization } });
if (!root.ok) throw new Error(`首页检查失败：HTTP ${root.status}`);
const html = await root.text();
const clientUrl = html.match(/"id":"@deepseek-ai\/dsh-client-connection","url":"([^"]+)"/)?.[1];
if (!clientUrl) throw new Error("未找到 DSH 连接插件脚本。");

const client = await fetch(new URL(clientUrl, base), { headers: { authorization } });
if (!client.ok) throw new Error(`插件脚本检查失败：HTTP ${client.status}`);
const clientSource = await client.text();
if (!clientSource.includes("isLoopback: true,")) {
  throw new Error("公网插件设置兼容补丁未生效。");
}

const settings = await fetch(base + "/api/settings.describe", {
  method: "POST",
  headers: { authorization, "content-type": "application/json" },
  body: JSON.stringify({
    type: "client-request",
    rpcId: crypto.randomUUID(),
    method: "settings.describe",
    payload: {},
  }),
});
if (!settings.ok) throw new Error(`设置接口检查失败：HTTP ${settings.status}`);
const envelope = await settings.json();
if (!envelope?.result?.ok) throw new Error("设置接口返回业务错误。");
const namespaces = new Set(envelope.result.value.namespaces.map((item) => item.ns));
for (const namespace of ["shell", "agent-loop", "web-search-deepseek"]) {
  if (!namespaces.has(namespace)) throw new Error(`缺少插件设置：${namespace}`);
}

console.log("检查通过：认证、网页、插件配置和设置接口均正常。");
