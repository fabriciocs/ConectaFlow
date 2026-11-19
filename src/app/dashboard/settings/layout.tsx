import { auth } from "@/lib/auth";
import { redirect } from "next/navigation";

export default async function SuperAdminSettingsLayout({ children }: { children: React.ReactNode }) {
  const session = await auth();
  if (session?.user?.role !== "SUPERADMIN") {
    redirect("/dashboard");
  }

  return children;
}
