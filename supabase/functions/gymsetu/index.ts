import { merge, type Row, subset, today, valid } from "./rules.ts";
const env = (key: string) => Deno.env.get(key) ?? "",
  url = env("SUPABASE_URL"),
  service = env("SUPABASE_SERVICE_ROLE_KEY");
const headers = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization,apikey,content-type,x-client-info",
  "Access-Control-Allow-Methods": "POST,GET,OPTIONS",
};
const response = (data: unknown, status = 200) =>
  Response.json(data, { headers, status });
async function rest(path: string, method = "GET", body?: unknown) {
  const r = await fetch(url + "/rest/v1/" + path, {
    method,
    headers: {
      apikey: service,
      Authorization: "Bearer " + service,
      "Content-Type": "application/json",
      Prefer: "return=representation",
    },
    body: JSON.stringify(body),
  });
  if (!r.ok) throw Error("database " + r.status);
  return r.json();
}
const one = async (path: string) => (await rest(path))[0];
async function dispatch() {
  if (env("DELIVERY_ENABLED") !== "yes" || !env("GRAPH_VERSION")) {
    return response({ disabled: true });
  }
  for (const g of await rest("gyms?select=owner_id,payload")) {
    const owner = g.owner_id,
      d = g.payload,
      token = env("WA_TOKEN_" + owner.replaceAll("-", "_")),
      phone = env("WA_PHONE_" + owner.replaceAll("-", "_"));
    if (
      !token || !phone || (await one("accounts?owner_id=eq." + owner)).suspended
    ) continue;
    for (const m of d.members) {
      if (m.deleted || !/^\d{10}$/.test(m.phone)) continue;
      const date = today(),
        diff = (Date.parse(m.until) - Date.parse(date)) / 86400000;
      const birthday = m.birthday === date.slice(8) + "-" + date.slice(5, 7);
      const send = async (
        kind: string,
        id: string,
        args: string[],
        media = "",
      ) => {
        const key = [owner, m.id, id, date].join(":");
        if (await one("deliveries?key=eq." + encodeURIComponent(key))) return;
        await rest("deliveries", "POST", { key, kind, owner_id: owner });
        const components: Row[] = [{
          type: "body",
          parameters: args.map((text) => ({ type: "text", text })),
        }];
        if (media) {
          const type = /\.mp4($|\?)/i.test(media) ? "video" : "image";
          components.unshift({
            type: "header",
            parameters: [{ type, [type]: { link: media } }],
          });
        }
        const name = "gymsetu_" + kind +
          (media ? (/\.mp4($|\?)/i.test(media) ? "_video" : "_image") : "");
        const r = await fetch(
          "https://graph.facebook.com/" + env("GRAPH_VERSION") + "/" + phone +
            "/messages",
          {
            method: "POST",
            headers: {
              Authorization: "Bearer " + token,
              "Content-Type": "application/json",
            },
            body: JSON.stringify({
              messaging_product: "whatsapp",
              to: "91" + m.phone,
              type: "template",
              template: {
                name,
                language: {
                  code: m.language === "Hindi"
                    ? "hi"
                    : m.language === "Telugu"
                    ? "te"
                    : "en_US",
                },
                components,
              },
            }),
          },
        );
        const data = await r.json();
        await rest("deliveries?key=eq." + encodeURIComponent(key), "PATCH", {
          status: r.ok ? "submitted" : "failed",
          provider_id: data.messages?.[0]?.id,
        });
      };
      if (
        m.service && d.policies?.renewals && !m.frozen && diff !== 0 &&
        (Math.abs(diff) <= 7 || diff < -7 && m.follow === "Continue daily") &&
        !d.payments.some((p: Row) => p.id === m.id && p.pending) &&
        m.draftDay !== date
      ) {
        await send("renewal", "renewal", [
          m.name,
          d.gym,
          m.until,
          m.link || "Contact reception",
        ]);
      }
      if (!m.marketing) continue;
      if (birthday && d.policies?.birthday) {
        await send("birthday", "birthday", [m.name, d.gym]);
      }
      for (const c of d.campaigns ?? []) {
        if (
          c.status !== "Approved" || c.branch !== m.branch || c.date !== date
        ) continue;
        const active = diff >= 0 && !m.frozen;
        if (
          c.group === "Active" && !active ||
          c.group === "Expired" && diff >= 0 ||
          c.group === "Birthdays" && !birthday ||
          c.group === "Inactive" &&
            (!active ||
              d.visits.some((v: Row) =>
                v.id === m.id &&
                Date.parse(date) - Date.parse(v.date) < 864000000
              ))
        ) continue;
        await send(
          "campaign",
          c.id,
          [m.name, c.caption.replace(/\s+/g, " ")],
          c.media,
        );
      }
    }
  }
  return response({ ok: true });
}
Deno.serve(async (req) => {
  try {
    const params = new URL(req.url).searchParams;
    if (req.method === "OPTIONS") return new Response("ok", { headers });
    if (
      req.method === "GET" && env("WA_VERIFY") &&
      params.get("hub.verify_token") === env("WA_VERIFY")
    ) return new Response(params.get("hub.challenge"));
    if (req.method !== "POST") return response({}, 405);
    const raw = await req.text();
    if (req.headers.has("x-razorpay-signature")) {
      if (
        !await valid(
          env("RAZORPAY_WEBHOOK_SECRET"),
          raw,
          req.headers.get("x-razorpay-signature")!,
        )
      ) return response({}, 401);
      const e = JSON.parse(raw);
      if (e.event === "payment_link.paid") {
        const l = e.payload.payment_link.entity, p = e.payload.payment.entity;
        if (
          l.status !== "paid" || p.status !== "captured" ||
          p.currency !== "INR" || p.amount !== l.amount_paid
        ) return response({}, 400);
        await rest("rpc/record_checkout", "POST", {
          reference: l.id,
          payment: p.id,
          total: p.amount,
        });
      }
      return response({ ok: true });
    }
    if (req.headers.has("x-hub-signature-256")) {
      if (
        !await valid(
          env("WA_APP_SECRET"),
          raw,
          req.headers.get("x-hub-signature-256")!.replace(/^sha256=/, ""),
        )
      ) return response({}, 401);
      for (const e of JSON.parse(raw).entry) {
        for (const c of e.changes) {
          for (const s of c.value.statuses ?? []) {
            await rest(
              "deliveries?provider_id=eq." + encodeURIComponent(s.id),
              "PATCH",
              { status: s.status },
            );
          }
        }
      }
      return response({ ok: true });
    }
    const auth = req.headers.get("Authorization") ?? "";
    if (env("JOB_SECRET") && auth === "Bearer " + env("JOB_SECRET")) {
      return await dispatch();
    }
    if (!auth.startsWith("Bearer ")) return response({}, 401);
    const ar = await fetch(url + "/auth/v1/user", {
      headers: { apikey: service, Authorization: auth },
    });
    if (!ar.ok) return response({}, 401);
    const u = await ar.json(), uid = u.id;
    if (!uid || !u.email_confirmed_at) return response({}, 403);
    const b = JSON.parse(raw), act = b.action;
    if (act === "admin") {
      if (!await one("operators?id=eq." + uid)) return response({}, 403);
      if (b.id && /^[a-f0-9-]{36}$/.test(b.id)) {
        const patch = typeof b.suspended === "boolean"
          ? { suspended: b.suspended }
          : b.extend === true
          ? {
            valid_until: new Date(Date.now() + 604800000).toISOString().slice(
              0,
              10,
            ),
            plan: "Trial",
          }
          : null;
        if (patch) await rest("accounts?owner_id=eq." + b.id, "PATCH", patch);
      }
      return response({ rows: await rest("accounts?order=created_at.desc") });
    }
    const own = await one("accounts?owner_id=eq." + uid);
    const coach = own ? null : await one(
      "coaches?email=eq." + encodeURIComponent(u.email.toLowerCase()),
    );
    const id = coach?.owner_id ?? uid,
      account = own ?? await one("accounts?owner_id=eq." + id);
    if (account?.suspended) return response({ blocked: true });
    if (
      env("ENFORCE_BILLING") === "yes" && account &&
      (!account.valid_until || account.valid_until <= today()) &&
      !(act === "link" && !b.member && !coach)
    ) {
      return response(coach ? { blocked: true } : { billing: true, account });
    }
    const g = await one("gyms?owner_id=eq." + id);
    if (act === "read") {
      return response({
        workspace: g
          ? {
            version: g.version,
            payload: coach ? subset(g.payload, coach) : g.payload,
            trainer: !!coach,
          }
          : null,
        account: own ?? null,
      });
    }
    if (act === "write") {
      if (b.expected !== (g?.version ?? 0) || Boolean(coach) !== b.trainer) {
        return response({ conflict: true, revoked: b.trainer && !coach });
      }
      const payload = coach ? merge(g.payload, b.payload, coach) : b.payload;
      const patch = {
        payload,
        version: b.expected + 1,
        updated_at: new Date().toISOString(),
      };
      const row = g
        ? (await rest(
          "gyms?owner_id=eq." + id + "&version=eq." + b.expected,
          "PATCH",
          patch,
        ))[0]
        : (await rest("gyms", "POST", { ...patch, owner_id: id }))[0];
      return response(
        row
          ? {
            version: row.version,
            canonical: coach ? subset(payload, coach) : undefined,
          }
          : { conflict: true },
      );
    }
    if (coach || !own || !g) return response({}, 403);
    if (act === "report") {
      return response({
        items: await rest(
          "deliveries?owner_id=eq." + id +
            "&order=created_at.desc&limit=100&select=kind,status,created_at",
        ),
      });
    }
    if (act === "ai" && env("AI_URL") && env("AI_KEY") && env("AI_MODEL")) {
      const r = await fetch(env("AI_URL"), {
        method: "POST",
        headers: {
          Authorization: "Bearer " + env("AI_KEY"),
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          model: env("AI_MODEL"),
          max_tokens: 200,
          messages: [{
            role: "system",
            content:
              "Gym studio assistant. Only use supplied facts. Never claim to perform actions.",
          }, {
            role: "user",
            content: JSON.stringify([b.prompt, b.context]).slice(0, 1300),
          }],
        }),
      });
      if (r.ok) {
        return response({ text: (await r.json()).choices[0].message.content });
      }
    }
    if (act === "link") {
      const suffix = b.member ? "_" + uid.replaceAll("-", "_") : "_PLATFORM",
        key = env("RZP_ID" + suffix),
        secret = env("RZP_SECRET" + suffix);
      if (
        !key || !secret ||
        (!key.startsWith("rzp_test_") && env("LIVE_PAYMENTS") !== "yes")
      ) return response({ disabled: true }, 503);
      const m = g.payload.members.find((x: Row) =>
        x.id === b.member && !x.deleted
      );
      if (
        b.member &&
        (!m ||
          g.payload.payments.some((p: Row) => p.id === b.member && p.pending))
      ) return response({}, 409);
      if (
        !m &&
        (!["Setup", "Monthly", "Yearly"].includes(b.plan) ||
          (b.plan === "Setup") === own.setup)
      ) return response({}, 400);
      const extra = (own.branches - 1) * 399;
      const amount = 100 *
        (m
          ? m.plan.price - (m.plan.discount ?? 0) - (m.credit ?? 0)
          : b.plan === "Setup"
          ? 299
          : b.plan === "Monthly"
          ? 799 + extra
          : 7999 + 12 * extra);
      if (!Number.isSafeInteger(amount) || amount <= 0) {
        return response({}, 400);
      }
      const r = await fetch("https://api.razorpay.com/v1/payment_links", {
        method: "POST",
        headers: {
          Authorization: "Basic " + btoa(key + ":" + secret),
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          amount,
          currency: "INR",
          accept_partial: false,
          description: m ? "Gym membership" : "GymSetu " + b.plan,
          reference_id: crypto.randomUUID(),
          notify: { sms: false, email: false },
        }),
      });
      if (!r.ok) return response({}, 502);
      const link = await r.json();
      await rest("checkout", "POST", {
        link_id: link.id,
        owner_id: id,
        member: m?.id,
        plan: b.plan,
        amount,
        credit: m?.credit ?? 0,
        days: m?.plan.days ??
          (b.plan === "Setup" ? 7 : b.plan === "Yearly" ? 365 : 30),
      });
      return response({ url: link.short_url });
    }
    return response({ disabled: true }, 503);
  } catch {
    return response({ error: "Could not process request" }, 400);
  }
});
