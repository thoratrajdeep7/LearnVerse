// Learnverse Ecosystem — Supabase Client Integration Layer
// Load Supabase JS v2 in your HTML before this file:
// <script src="https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2"></script>

const SUPABASE_URL = 'https://qiwpyjdvzojozyyevtjq.supabase.co';
const SUPABASE_ANON_KEY = 'sb_publishable_PYGA3v4X5skOUHEMRacrDQ_0sPGPIE1';

const supabaseClient = window.supabase.createClient(SUPABASE_URL, SUPABASE_ANON_KEY);

// ==================== AUTH & PROFILE ====================
async function signInWithEmail(identifier, password) {
  const email = identifier.includes('@') ? identifier : `${identifier}@learnverse.school`;
  const { data, error } = await supabaseClient.auth.signInWithPassword({ email, password });
  if (error) throw error;
  return data;
}

async function signInWithGoogle() {
  const { data, error } = await supabaseClient.auth.signInWithOAuth({
    provider: 'google',
    options: { redirectTo: window.location.href }
  });
  if (error) throw error;
  return data;
}

async function signOut() {
  const { error } = await supabaseClient.auth.signOut();
  if (error) throw error;
}

async function getCurrentProfile() {
  const { data: { user } } = await supabaseClient.auth.getUser();
  if (!user) return null;
  const { data, error } = await supabaseClient
    .from('profiles')
    .select('id, full_name, student_code, role, is_verified_teacher, assigned_grades, homeroom_class, class_name, roll_number, has_parent_pin, xp, streak_count, last_active_date')
    .eq('id', user.id)
    .single();
  if (error) throw error;
  return data;
}

// ==================== STUDENT & PARENT ====================
async function getAssignmentsForGrade(grade) {
  const { data, error } = await supabaseClient
    .from('assignments')
    .select('*, study_resources(*), mcq_questions(id, question_text, options_json, correct_index)')
    .eq('grade', grade)
    .order('created_at', { ascending: false });
  if (error) throw error;
  return data;
}

async function getStudyResources(grade) {
  const { data, error } = await supabaseClient
    .from('study_resources')
    .select('*')
    .eq('grade', grade)
    .order('subject', { ascending: true });
  if (error) throw error;
  return data;
}

async function submitHomeworkCheck(assignmentId, studentId, mcqScore) {
  const { data, error } = await supabaseClient
    .from('submissions')
    .upsert({
      assignment_id: assignmentId,
      student_id: studentId,
      mcq_score: mcqScore,
      marked_done: true
    }, { onConflict: 'assignment_id,student_id' })
    .select()
    .single();
  if (error) throw error;
  return data;
}

async function setupParentPin(studentId, parentCode, pin) {
  const { data, error } = await supabaseClient.functions.invoke('parent-pin', {
    body: { student_id: studentId, action: 'setup_pin', parent_code: parentCode, pin }
  });
  if (error) throw error;
  return data;
}

async function verifyParentPinAndGetNotes(studentId, pin) {
  const { data, error } = await supabaseClient.functions.invoke('parent-pin', {
    body: { student_id: studentId, pin }
  });
  if (error) throw error;
  return data;
}

// ==================== VERIFIED TEACHER & CLASS TEACHER ====================
async function getStudentsForClass(className) {
  const { data, error } = await supabaseClient
    .from('profiles')
    .select('id, full_name, class_name, roll_number, xp, streak_count')
    .eq('role', 'student')
    .eq('class_name', className)
    .order('roll_number', { ascending: true });
  if (error) throw error;
  return data;
}

async function publishAssignmentWithMcqs({ teacherId, grade, className, subject, title, tasksText, resourceId, mcqs }) {
  const { data: assignment, error: aErr } = await supabaseClient
    .from('assignments')
    .insert({
      teacher_id: teacherId,
      grade,
      class_name: className,
      subject,
      title,
      tasks_text: tasksText,
      resource_id: resourceId || null
    })
    .select()
    .single();
  if (aErr) throw aErr;

  if (mcqs && mcqs.length > 0) {
    const rows = mcqs.map(m => ({
      assignment_id: assignment.id,
      question_text: m.question_text,
      options_json: m.options_json,
      correct_index: m.correct_index
    }));
    const { error: mErr } = await supabaseClient.from('mcq_questions').insert(rows);
    if (mErr) throw mErr;
  }
  return assignment;
}

async function flagBlankCopy(assignmentId, studentId, teacherId) {
  const { data, error } = await supabaseClient
    .from('submissions')
    .upsert({
      assignment_id: assignmentId,
      student_id: studentId,
      marked_done: false,
      blank_copy_flagged: true,
      flagged_by_teacher_id: teacherId,
      flagged_at: new Date().toISOString()
    }, { onConflict: 'assignment_id,student_id' })
    .select()
    .single();
  if (error) throw error;
  return data;
}

async function sendPrivateNote(teacherId, studentId, audience, noteText) {
  const { data, error } = await supabaseClient
    .from('private_notes')
    .insert({ teacher_id: teacherId, student_id: studentId, audience, note_text: noteText })
    .select()
    .single();
  if (error) throw error;
  return data;
}

async function saveClassAttendance(className, teacherId, dateStr, records) {
  const rows = records.map(r => ({
    class_name: className,
    student_id: r.student_id,
    roll_number: r.roll_number,
    attendance_date: dateStr,
    status: r.present ? 'present' : 'absent',
    marked_by_teacher_id: teacherId
  }));
  const { data, error } = await supabaseClient
    .from('attendance')
    .upsert(rows, { onConflict: 'class_name,student_id,attendance_date' })
    .select();
  if (error) throw error;
  return data;
}

window.LearnverseAPI = {
  supabaseClient,
  signInWithEmail,
  signInWithGoogle,
  signOut,
  getCurrentProfile,
  getAssignmentsForGrade,
  getStudyResources,
  submitHomeworkCheck,
  setupParentPin,
  verifyParentPinAndGetNotes,
  getStudentsForClass,
  publishAssignmentWithMcqs,
  flagBlankCopy,
  sendPrivateNote,
  saveClassAttendance
};
