"use client";

import Link from "@/components/app-link";
import { useSession } from "next-auth/react";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { AlertTriangle, Palette, Settings2, ShieldCheck, Users, Activity } from "lucide-react";

const sections = [
  { href: "/dashboard/settings", title: "Identidade e configuração", description: "Nome, logo, favicon, timezone e cadastro público.", icon: Palette },
  { href: "/dashboard/users", title: "Usuários e acesso", description: "Gerencie usuários, papéis e permissões administrativas.", icon: Users },
  { href: "/dashboard/system-monitor", title: "Saúde da plataforma", description: "Acompanhe processo, conexões e indicadores operacionais.", icon: Activity },
  { href: "/dashboard/oauth", title: "Integrações e OAuth", description: "Controle clientes OAuth e acessos de integrações.", icon: Settings2 },
];

export default function AdminPage() {
  const { data } = useSession();
  const isSuperAdmin = data?.user?.role === "SUPERADMIN";

  if (!isSuperAdmin) {
    return <Card className="mx-auto max-w-xl"><CardHeader><CardTitle className="flex items-center gap-2"><AlertTriangle className="h-5 w-5 text-amber-600" />Acesso restrito</CardTitle><CardDescription>Esta área é exclusiva para super administradores.</CardDescription></CardHeader></Card>;
  }

  return <div className="space-y-6">
    <div><p className="text-sm font-medium text-primary">Administração</p><h1 className="text-3xl font-bold tracking-tight">Configure a experiência do app</h1><p className="mt-1 text-muted-foreground">Gerencie identidade, acesso, integrações e saúde da plataforma em um só lugar.</p></div>
    <Card className="border-primary/20 bg-primary/5"><CardHeader><CardTitle className="flex items-center gap-2"><ShieldCheck className="h-5 w-5" />Controles de super administrador</CardTitle><CardDescription>Alterações globais devem ser revisadas, auditadas e aplicadas com cuidado.</CardDescription></CardHeader></Card>
    <div className="grid gap-4 md:grid-cols-2">{sections.map(({ href, title, description, icon: Icon }) => <Link href={href} key={href}><Card className="h-full transition-colors hover:border-primary/50"><CardHeader><CardTitle className="flex items-center gap-2"><Icon className="h-5 w-5 text-primary" />{title}</CardTitle><CardDescription>{description}</CardDescription></CardHeader><CardContent><span className="text-sm font-medium text-primary">Abrir módulo →</span></CardContent></Card></Link>)}</div>
  </div>;
}
