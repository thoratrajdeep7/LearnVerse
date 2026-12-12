// Learnverse Ecosystem — Class Teacher Attendance Module (Task 5)
// Mounts into #classTeacherMount inside teacher_app.html via window.LearnverseAttendance.mount()

(function () {
  function todayIso() {
    const d = new Date();
    const y = d.getFullYear();
    const m = String(d.getMonth() + 1).padStart(2, "0");
    const day = String(d.getDate()).padStart(2, "0");
    return `${y}-${m}-${day}`;
  }

  function escapeCsv(val) {
    const s = String(val ?? "");
    return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
  }

  function mount(containerId, { teacher, students, liveMode }) {
    const root = document.getElementById(containerId);
    if (!root) return;

    const className = teacher?.homeroom_class || "Grade 8-A";
    const rows = (students || []).map((s, idx) => ({
      student_id: s.id,
      roll_number: s.roll_number ?? idx + 1,
      full_name: s.full_name || `Student ${idx + 1}`,
      present: false,
      status: "pending"
    }));

    let selectedDate = todayIso();
    let statusMessage = "";

    function render() {
      const presentCount = rows.filter((r) => r.status === "present").length;
      const absentCount = rows.filter((r) => r.status === "absent").length;

      root.innerHTML = `
        <div class="space-y-4">
          <div class="flex flex-wrap items-center justify-between gap-3">
            <div>
              <h2 class="text-base font-bold text-amber-300">📋 Class Teacher Attendance — ${className}</h2>
              <p class="text-xs text-slate-400">Check Present students, then click Complete to mark all unchecked students Absent.</p>
            </div>
            <div class="flex flex-wrap items-center gap-2">
              <input id="attDateInput" type="date" value="${selectedDate}"
                class="px-3 py-1.5 rounded-xl bg-slate-950 border border-slate-700 text-xs font-semibold text-slate-200" />
              <button id="attSelectAllBtn" type="button"
                class="btn-3d px-3 py-1.5 rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-700 text-xs font-bold">
                ☑ Select All Present
              </button>
              <button id="attAddRowBtn" type="button"
                class="btn-3d px-3 py-1.5 rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-700 text-xs font-bold">
                + Add Roll Row
              </button>
            </div>
          </div>

          <div class="overflow-x-auto rounded-xl border border-slate-800 bg-slate-950/60">
            <table class="w-full text-left text-xs">
              <thead class="text-slate-400 border-b border-slate-800 bg-slate-900/70">
                <tr>
                  <th class="py-2.5 px-3 w-20">Roll No.</th>
                  <th class="py-2.5 px-3">Student Name</th>
                  <th class="py-2.5 px-3 text-center w-28">Present (${selectedDate})</th>
                  <th class="py-2.5 px-3 text-right w-28">Status</th>
                </tr>
              </thead>
              <tbody class="divide-y divide-slate-800/70">
                ${rows.map((r, i) => `
                  <tr class="hover:bg-slate-900/40">
                    <td class="py-2 px-3">
                      <input type="number" min="1" data-idx="${i}" value="${r.roll_number}"
                        class="att-roll w-14 px-2 py-1 rounded-lg bg-slate-900 border border-slate-700 text-xs font-bold text-center" />
                    </td>
                    <td class="py-2 px-3">
                      <input type="text" data-idx="${i}" value="${r.full_name}"
                        class="att-name w-full px-2.5 py-1 rounded-lg bg-slate-900 border border-slate-700 text-xs" />
                    </td>
                    <td class="py-2 px-3 text-center">
                      <input type="checkbox" data-idx="${i}" ${r.present ? "checked" : ""}
                        class="att-check w-4 h-4 accent-emerald-400 cursor-pointer" />
                    </td>
                    <td class="py-2 px-3 text-right font-bold uppercase ${
                      r.status === "present" ? "text-emerald-300" : r.status === "absent" ? "text-rose-300" : "text-slate-500"
                    }">
                      ${r.status}
                    </td>
                  </tr>
                `).join("")}
              </tbody>
            </table>
          </div>

          <div class="flex flex-wrap items-center justify-between gap-3 pt-1">
            <div class="text-xs text-slate-300">
              ${statusMessage || `Summary: <strong class="text-emerald-300">${presentCount} Present</strong> • <strong class="text-rose-300">${absentCount} Absent</strong>`}
            </div>
            <div class="flex flex-wrap gap-2">
              <button id="attExportCsvBtn" type="button"
                class="btn-3d px-4 py-2 rounded-xl bg-sky-500 text-slate-950 text-xs font-extrabold">
                ⬇ Export CSV / Excel
              </button>
              <button id="attCompleteBtn" type="button"
                class="btn-3d px-4 py-2 rounded-xl bg-emerald-400 text-slate-950 text-xs font-extrabold">
                ✓ Complete &amp; Mark Unchecked Absent
              </button>
            </div>
          </div>
        </div>
      `;

      // Wire events
      document.getElementById("attDateInput").addEventListener("change", (e) => {
        selectedDate = e.target.value || todayIso();
        render();
      });

      document.querySelectorAll(".att-roll").forEach((inp) => {
        inp.addEventListener("input", (e) => {
          rows[Number(e.target.dataset.idx)].roll_number = Number(e.target.value) || 1;
        });
      });

      document.querySelectorAll(".att-name").forEach((inp) => {
        inp.addEventListener("input", (e) => {
          rows[Number(e.target.dataset.idx)].full_name = e.target.value;
        });
      });

      document.querySelectorAll(".att-check").forEach((chk) => {
        chk.addEventListener("change", (e) => {
          const idx = Number(e.target.dataset.idx);
          rows[idx].present = e.target.checked;
        });
      });

      document.getElementById("attSelectAllBtn").addEventListener("click", () => {
        const allChecked = rows.every((r) => r.present);
        rows.forEach((r) => { r.present = !allChecked; });
        render();
      });

      document.getElementById("attAddRowBtn").addEventListener("click", () => {
        const nextRoll = rows.length ? Math.max(...rows.map((r) => Number(r.roll_number) || 0)) + 1 : 1;
        rows.push({
          student_id: `local-student-${Date.now()}`,
          roll_number: nextRoll,
          full_name: `New Student ${nextRoll}`,
          present: false,
          status: "pending"
        });
        render();
      });

      document.getElementById("attCompleteBtn").addEventListener("click", async () => {
        rows.forEach((r) => {
          r.status = r.present ? "present" : "absent";
        });

        if (liveMode && window.LearnverseAPI) {
          try {
            await window.LearnverseAPI.saveClassAttendance(className, teacher.id, selectedDate, rows);
            statusMessage = `Saved to Supabase for ${selectedDate}!`;
          } catch (err) {
            statusMessage = `Save failed: ${err.message}`;
          }
        } else {
          statusMessage = `Marked ${rows.filter((r) => r.status === "present").length} Present, ${rows.filter((r) => r.status === "absent").length} Absent for ${selectedDate}.`;
        }
        render();
      });

      document.getElementById("attExportCsvBtn").addEventListener("click", () => {
        const header = ["Roll Number", "Student Name", "Class", "Date", "Status"];
        const lines = [header.map(escapeCsv).join(",")];
        rows.forEach((r) => {
          const finalStatus = r.status === "pending" ? (r.present ? "present" : "absent") : r.status;
          lines.push([r.roll_number, r.full_name, className, selectedDate, finalStatus].map(escapeCsv).join(","));
        });
        const blob = new Blob([lines.join("\n")], { type: "text/csv;charset=utf-8;" });
        const url = URL.createObjectURL(blob);
        const a = document.createElement("a");
        a.href = url;
        a.download = `attendance_${className.replace(/\s+/g, "_")}_${selectedDate}.csv`;
        document.body.appendChild(a);
        a.click();
        a.remove();
        URL.revokeObjectURL(url);
      });
    }

    render();
  }

  window.LearnverseAttendance = { mount };
})();
