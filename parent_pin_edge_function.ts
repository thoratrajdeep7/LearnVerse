// Deploy as "parent-pin". Supports student setup/verify + verified teacher PIN reset.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const reply = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
const hash = async (s: string) =>
  Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s))))
    .map((b) => b.toString(16).padStart(2, "0")).join("");

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const token = (req.headers.get("Authorization") ?? "").replace("Bearer ", "");
    const { data: { user } } = await db.auth.getUser(token);
    if (!user) return reply({ error: "Please sign in again." }, 401);

    const { action, pin, parent_code, student_id } = await req.json();

    // Verified Teacher-Assisted Parent PIN Reset Flow
    if (action === "teacher_reset_pin") {
      const { data: teacherProf } = await db
        .from("profiles")
        .select("id, role, is_verified_teacher")
        .eq("id", user.id)
        .maybeSingle();
      if (!teacherProf || teacherProf.role !== "teacher" || !teacherProf.is_verified_teacher) {
        return reply({ reset: false, error: "Only verified teachers can reset a Parent PIN." }, 403);
      }
      const targetId = String(student_id ?? "").trim();
      if (!targetId) return reply({ reset: false, error: "Student ID is required." }, 400);

      await db.from("parent_secrets").upsert({ student_id: targetId }, { onConflict: "student_id" });
      const [secRes, profRes] = await Promise.all([
        db.from("parent_secrets").update({ pin_hash: null, tries: 0, locked_until: null }).eq("student_id", targetId),
        db.from("profiles").update({ has_parent_pin: false }).eq("id", targetId),
      ]);
      if (secRes.error || profRes.error) {
        return reply({ reset: false, error: "Could not reset Parent PIN." }, 500);
      }
      return reply({ reset: true, student_id: targetId });
    }

    const fail = (error: string) => reply({ activated: false, unlocked: false, error });
    if (!/^\d{4}$/.test(String(pin))) return fail("PIN must be exactly 4 digits.");

    // Ensure profile & parent_secrets row exist for Google/Email OTP users
    await db.from("profiles").upsert({
      id: user.id,
      full_name: user.user_metadata?.full_name || user.email?.split("@")[0] || "Student",
      role: "student",
    }, { onConflict: "id" });

    await db.from("parent_secrets").upsert({ student_id: user.id }, { onConflict: "student_id" });

    const { data: ok } = await db.rpc("use_pin_attempt", { sid: user.id });
    if (!ok) return fail("Cannot verify now. Try again in 15 minutes or ask the school.");

    const { data: s } = await db.from("parent_secrets").select("*").eq("student_id", user.id).maybeSingle();
    if (!s) return fail("Parent record not initialized.");
    const pinHash = await hash(`${user.id}:${pin}`);

    if (action === "setup_pin") {
      const code = String(parent_code ?? "").trim().toLowerCase();
      if (!code) return fail("Please enter a Parent ID (e.g., parent0001).");
      if (s.pin_hash) return fail("Parent PIN is already set.");
      // If a seeded parent_code already exists, require match; otherwise save the new user's chosen Parent ID
      if (s.parent_code && code !== s.parent_code.trim().toLowerCase()) {
        return fail("Parent ID does not match.");
      }
      const a = await db.from("parent_secrets").update({ parent_code: code, pin_hash: pinHash, tries: 0 }).eq("student_id", user.id);
      const b = await db.from("profiles").update({ has_parent_pin: true }).eq("id", user.id);
      if (a.error || b.error) return fail("Could not save the PIN.");
      return reply({ activated: true });
    }

    if (!s.pin_hash) return fail("Parent PIN is not set up yet.");
    if (s.pin_hash !== pinHash) return fail("Incorrect 4-digit Parent PIN.");

    await db.from("parent_secrets").update({ tries: 0 }).eq("student_id", user.id);
    const [notes, attendance, flags] = await Promise.all([
      db.from("private_notes").select("id, note_text, created_at, teacher:profiles!private_notes_teacher_id_fkey(full_name)")
        .eq("student_id", user.id).eq("audience", "parent").order("created_at", { ascending: false }),
      db.from("attendance").select("attendance_date, status, class_name")
        .eq("student_id", user.id).order("attendance_date", { ascending: false }).limit(30),
      db.from("submissions").select("id, flagged_at, assignment:assignments(title, subject, due_date)")
        .eq("student_id", user.id).eq("blank_copy_flagged", true),
    ]);
    return reply({ unlocked: true, notes: notes.data ?? [], attendance: attendance.data ?? [], blank_flags: flags.data ?? [] });
  } catch (_) {
    return reply({ error: "Server error." }, 500);
  }
});
