import { merge, type Row, subset, today, valid } from "./rules.ts";
const sample = () =>
  ({
    members: [{
      id: "1",
      branch: "A",
      name: "T",
      photo: "x",
      until: today(),
      credit: 200,
    }, { id: "2", branch: "B" }],
    expenses: [1],
    payments: [2],
    visits: [],
    leads: [],
    log: [],
    staff: [3],
  }) as Row;
const coach = { branch: "A", email: "a@example.invalid", rights: ["Check in"] };
function check(v: boolean) {
  if (!v) throw Error("failed assertion");
}
Deno.test("trainer receives one branch, no owner ledgers", () => {
  const x: Row = subset(sample(), coach);
  check(
    x.members.length === 1 && !x.members[0].credit && !x.expenses && !x.staff &&
      x.payments.length === 0,
  );
});
Deno.test("trainer cannot renew, approve money, or edit without permission", () => {
  const d = sample(), x = subset(d, coach);
  x.members[0].until = "2040-01-01";
  const next = merge(d, { ...x, payments: [] }, coach);
  check(next.members[0].until === today() && next.payments.length === 1);
  x.members[0].name = "Changed";
  let failed = false;
  try {
    merge(d, x, coach);
  } catch {
    failed = true;
  }
  check(failed);
});
Deno.test("check-in rejects other branches and expired passes", () => {
  for (const id of ["1", "2"]) {
    const d = sample();
    d.members[0].until = "2020-01-01";
    const x = subset(d, coach);
    x.visits.push({ id, date: today() });
    let failed = false;
    try {
      merge(d, x, coach);
    } catch {
      failed = true;
    }
    check(failed);
  }
});
Deno.test("valid check-in adds owner audit event", () => {
  const d = sample(), x = subset(d, coach);
  x.visits.push({ id: "1", date: today() });
  merge(d, x, coach);
  check(d.visits.length === 1 && d.log[0].role === "Trainer");
});
Deno.test("unsigned webhook rejected", async () =>
  check(!await valid("", "{}", "")));
