export type DateRange =
  | { ok: true; from: Date; to: Date }
  | { ok: false; error: string };

const ISO_DAY = /^\d{4}-\d{2}-\d{2}$/;
const MAX_DAYS = 366;

export function parseDateRange(from?: string, to?: string): DateRange {
  if (!from || !to) {
    return { ok: false, error: "from and to are required" };
  }
  if (!ISO_DAY.test(from) || !ISO_DAY.test(to)) {
    return { ok: false, error: "dates must be YYYY-MM-DD" };
  }
  const start = new Date(from);
  const end = new Date(to);
  const days = (end.getTime() - start.getTime()) / 86400000;
  if (days < 0 || days > MAX_DAYS) {
    return { ok: false, error: "range must be 0 to 366 days" };
  }
  return { ok: true, from: start, to: end };
}
