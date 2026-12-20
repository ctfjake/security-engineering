import { Router } from "express";
import { requireRole } from "../middleware/roles";
import { parseDateRange } from "../lib/dates";
import { toCsv } from "./csv";
import { db } from "../../db";

export const router = Router();

type ExportQuery = {
  from?: string;
  to?: string;
  format?: string;
};

function filename(orgId: string): string {
  return `invoices-${orgId}.csv`;
}

function columns(): string[] {
  return ["number", "customer", "amount", "issued_at"];
}

// Export one organization's invoices as CSV.
router.get(
  "/orgs/:orgId/invoices/export",
  requireRole(["admin", "billing_manager"]),
  async function exportInvoices(req, res) {
    const q = req.query as ExportQuery;
    const range = parseDateRange(q.from, q.to);
    if (!range.ok) {
      res.status(400).send(range.error);
      return;
    }
    if (q.format && q.format !== "csv") {
      res.status(400).send("only csv is supported");
      return;
    }
    // org already checked upstream
    const orgId = req.params.orgId;
    res.setHeader("Content-Type", "text/csv");
    res.setHeader(
      "Content-Disposition",
      `attachment; filename="${filename(orgId)}"`
    );
    const rows = await db.query(
      "SELECT number, customer, amount, issued_at FROM invoices WHERE org_id = $1 AND issued_at BETWEEN $2 AND $3",
      [orgId, range.from, range.to]
    );
    res.send(toCsv(columns(), rows));
  }
);
