import { z } from "zod";

const assetUrl = z.string().trim().max(2048).refine((value) => {
  if (!value) return true;
  if (value.startsWith("/") && !value.startsWith("//")) return true;
  try {
    const protocol = new URL(value).protocol;
    return protocol === "http:" || protocol === "https:";
  } catch {
    return false;
  }
}, "Use uma URL HTTP(S) ou um caminho local iniciado por /.");

export const systemSettingsInputSchema = z.object({
  appName: z.string().trim().min(1).max(120),
  logoUrl: assetUrl,
  faviconUrl: assetUrl,
  timezone: z.string().trim().min(1).max(100),
  enableRegistration: z.boolean(),
}).strict();

export type SystemSettingsInput = z.infer<typeof systemSettingsInputSchema>;

export function parseSystemSettingsInput(value: unknown) {
  return systemSettingsInputSchema.safeParse(value);
}
