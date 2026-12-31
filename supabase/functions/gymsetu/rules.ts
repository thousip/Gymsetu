export type Row = Record<string, any>;
export const today = () =>
  new Date(Date.now() + 19800000).toISOString().slice(0, 10);
const equal = (a: unknown, b: unknown) =>
  JSON.stringify(a) === JSON.stringify(b);
export function subset(d: Row, c: Row) {
  const filter = (k: string) => d[k].filter((m: Row) => m.branch === c.branch);
  return {
    gym: d.gym,
    branches: [c.branch],
    rights: c.rights,
    plans: d.plans,
    members: filter("members").map((m: Row) => {
      const { credit, link, previous, marketing, service, ...v } = m;
      return v;
    }),
    visits: filter("visits"),
    leads: c.rights.includes("Enquiries") ? filter("leads") : [],
    payments: [],
    log: [],
  };
}
export function merge(d: Row, p: Row, c: Row) {
  const before = subset(d, c),
    allowed = (v: string) => c.rights.includes(v),
    changes: string[] = [];
  const fields = ["name", "phone", "photo", "birthday", "plan", "language"],
    coaching = ["progress", "cm", "workout", "diet"];
  for (const input of p.members) {
    if (input.branch !== c.branch) throw Error("branch");
    let m = d.members.find((x: Row) => x.id === input.id);
    if (!m) {
      if (!allowed("Add members") || !/^[0-9a-f]{32}$/.test(input.id)) {
        throw Error("create");
      }
      m = {
        id: input.id,
        branch: c.branch,
        until: "2000-01-01",
        joined: today(),
      };
      for (const k of fields) if (k in input) m[k] = input[k];
      d.members.push(m);
      changes.push("Added " + m.name);
      continue;
    }
    if (m.branch !== c.branch || m.deleted) continue;
    const diff = fields.filter((k) => !equal(input[k], m[k]));
    if (diff.length) {
      if (!allowed("Edit members")) throw Error("edit");
      m.previous = Object.fromEntries(fields.map((k) => [k, m[k] ?? null]));
      for (const k of diff) m[k] = input[k];
      changes.push("Edited " + m.name);
    }
    for (const k of coaching) {
      if (!equal(input[k], m[k])) {
        if (!allowed("Coaching")) throw Error("coaching");
        m[k] = input[k];
        changes.push("Coaching " + m.name);
      }
    }
    if (input.deleted === true) {
      if (!allowed("Remove members")) throw Error("remove");
      m.deleted = true;
      changes.push("Removed " + m.name);
    }
  }
  for (const v of p.visits) {
    if (before.visits.some((x: Row) => x.id === v.id && x.date === v.date)) {
      continue;
    }
    const m = d.members.find((x: Row) => x.id === v.id);
    if (
      !allowed("Check in") || v.date !== today() || !m || !m.photo ||
      m.branch !== c.branch || m.until < today() || m.frozen || m.deleted ||
      d.visits.some((x: Row) => x.id === v.id && x.date === today())
    ) throw Error("check-in");
    d.visits.unshift({ id: v.id, date: today(), branch: c.branch });
    changes.push("Checked in " + m.name);
  }
  if (allowed("Enquiries") && !equal(p.leads, before.leads)) {
    d.leads = [
      ...d.leads.filter((x: Row) => x.branch !== c.branch),
      ...p.leads.map((x: Row) => ({ ...x, branch: c.branch })),
    ];
    changes.push("Updated enquiries");
  }
  for (const text of new Set(changes)) {
    d.log.unshift({
      role: "Trainer",
      branch: c.branch,
      text: c.email + " • " + text,
      at: new Date().toISOString(),
    });
  }
  return d;
}
export async function valid(secret: string, raw: string, signature: string) {
  if (!secret || !/^[0-9a-f]{64}$/.test(signature)) return false;
  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey(
    "raw",
    enc.encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["verify"],
  );
  return crypto.subtle.verify(
    "HMAC",
    key,
    Uint8Array.from(signature.match(/../g)!, (x) => parseInt(x, 16)),
    enc.encode(raw),
  );
}
