import { auth } from "@/lib/auth";
import { prisma } from "@/lib/prisma";
import { NextResponse } from "next/server";
import { withPrivilegedAdministration } from "@/lib/tenancy/privileged";
import { z } from "zod";

const notificationSchema = z.object({
    title: z.string().trim().min(1).max(180),
    message: z.string().trim().min(1).max(4000),
    type: z.string().trim().min(1).max(32).default("INFO"),
    href: z.string().trim().max(2048).refine(v => !v || (v.startsWith("/") && !v.startsWith("//")) || /^https:\/\//i.test(v)).optional(),
    targetUserId: z.string().min(1).optional(),
    broadcast: z.boolean().default(false),
}).strict().refine(v => v.broadcast !== !!v.targetUserId, { message: "Choose one recipient mode" });

export async function GET() {
    const session = await auth();
    if (!session?.user?.id) return NextResponse.json({ status: false, error: "Unauthorized" }, { status: 401 });
    try {
        const notifications = await prisma.notification.findMany({
            where: { userId: session.user.id },
            orderBy: { createdAt: "desc" },
            take: 50,
        });
        return NextResponse.json({ status: true, message: "Notifications fetched successfully", data: notifications }, { headers: { "Cache-Control": "no-store" } });
    } catch {
        return NextResponse.json({ status: false, error: "Error fetching notifications" }, { status: 500 });
    }
}

export async function POST(request: Request) {
    type Emission = { userId: string; id?: string; title: string; message: string; type: string; href?: string; createdAt: string };
    const emissions: Emission[] = [];
    const result = await withPrivilegedAdministration(request, { name: "PLATFORM_NOTIFICATION_SEND", action: "MANAGE", resourceType: "Notification" }, async (tx) => {
        let body: unknown;
        try { body = await request.json(); }
        catch { return { status: 400, data: { status: false, error: "Invalid JSON" } }; }
        const parsed = notificationSchema.safeParse(body);
        if (!parsed.success) return { status: 400, data: { status: false, error: "Validation error", issues: parsed.error.flatten().fieldErrors } };
        const { title, message, type, href, targetUserId, broadcast } = parsed.data;
        if (broadcast) {
            const users = await tx.user.findMany({ select: { id: true } });
            await tx.notification.createMany({ data: users.map(u => ({
                userId: u.id, title, message, type, href, read: false,
            })) });
            for (const u of users) emissions.push({ userId: u.id, title, message, type, href, createdAt: new Date().toISOString() });
            return { data: { status: true, message: "Notifications broadcasted successfully", data: { count: users.length } } };
        }
        const recipient = await tx.user.findUnique({ where: { id: targetUserId! }, select: { id: true } });
        if (!recipient) return { status: 404, data: { status: false, error: "Recipient not found" } };
        const notification = await tx.notification.create({
            data: { userId: recipient.id, title, message, type, href },
        });
        emissions.push({ id: notification.id, userId: recipient.id, title, message, type, href, createdAt: notification.createdAt.toISOString() });
        return { data: { status: true, message: "Notification sent successfully" } };
    });
    // Do not emit before the database transaction and privileged audit commit.
    if (result.ok && global.io) {
        for (const event of emissions) global.io.to(`user:${event.userId}`).emit("notification:new", event);
    }
    return result;
}
