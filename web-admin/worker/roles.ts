// Who may do what. Each role can do everything the ones before it can. Also used by the web app,
// to leave out buttons; the Worker is what decides.

export const ROLES = ["viewer", "moderator", "admin", "system_admin"] as const;
export type Role = (typeof ROLES)[number];

/** The lowest role for each kind of change. Reading needs `viewer`. */
export const NEEDS = {
  /** Names and avatars, reports, suspensions, notes. */
  moderate: "moderator",
  /** IDs, phones, account recovery, friends, deleting players. */
  manage: "admin",
  /** Admins, their sessions, the audit log. */
  system: "system_admin",
} as const satisfies Record<string, Role>;

export const isRole = (value: unknown): value is Role => ROLES.includes(value as Role);
export const may = (role: Role, need: keyof typeof NEEDS) => ROLES.indexOf(role) >= ROLES.indexOf(NEEDS[need]);
