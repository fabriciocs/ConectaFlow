"use client";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";

type Props = {
  idPrefix: string; reason: string; setReason: (value: string) => void;
  totp: string; setTotp: (value: string) => void;
};
export function AdminStepUpFields({ idPrefix, reason, setReason, totp, setTotp }: Props) {
  return <div className="space-y-3 rounded-md border p-3">
    <p className="text-xs text-muted-foreground">Alterações exigem justificativa e um código MFA novo.</p>
    <div className="space-y-1">
      <Label htmlFor={idPrefix + "-reason"}>Justificativa</Label>
      <Input id={idPrefix + "-reason"} minLength={5} maxLength={240} required autoComplete="off"
        value={reason} onChange={e => setReason(e.target.value)} />
    </div>
    <div className="space-y-1">
      <Label htmlFor={idPrefix + "-totp"}>Código TOTP</Label>
      <Input id={idPrefix + "-totp"} type="password" inputMode="numeric" maxLength={6}
        pattern="[0-9]{6}" required autoComplete="one-time-code" value={totp}
        onChange={e => setTotp(e.target.value.replace(/[^0-9]/g, "").slice(0, 6))} />
    </div>
  </div>;
}
