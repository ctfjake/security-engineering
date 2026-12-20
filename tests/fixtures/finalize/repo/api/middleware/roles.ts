import type { Request, Response, NextFunction } from "express";

// Allow the request only if the caller has one of the roles.
export function requireRole(roles: string[]) {
  return (req: Request, res: Response, next: NextFunction) => {
    const role = req.user?.role;
    if (!role || !roles.includes(role)) {
      res.status(403).send("forbidden");
      return;
    }
    next();
  };
}
