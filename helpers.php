<?php
declare(strict_types=1);

/**
 * Shared view / utility helpers for RepBase.
 */

// -------------------------------------------------------
// Output escaping
// -------------------------------------------------------

function e(mixed $v): string
{
    return htmlspecialchars((string) $v, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
}

// -------------------------------------------------------
// Session helpers
// -------------------------------------------------------

function session_start_safe(): void
{
    if (session_status() === PHP_SESSION_NONE) {
        session_set_cookie_params(['httponly' => true, 'samesite' => 'Lax']);
        ini_set('session.use_strict_mode', '1');
        session_start();

        // Every page starts its session here, so every POST is checked once.
        if (($_SERVER['REQUEST_METHOD'] ?? '') === 'POST') {
            $sent = $_POST['csrf'] ?? '';
            if (!is_string($sent) || !hash_equals(csrf_token(), $sent)) {
                http_response_code(403);
                exit('Your form expired. Go back, reload the page and try again.');
            }
        }
    }
}

function csrf_token(): string
{
    return $_SESSION['csrf'] ??= bin2hex(random_bytes(32));
}

function csrf_field(): string
{
    return '<input type="hidden" name="csrf" value="' . csrf_token() . '">';
}

/**
 * Require a logged-in member; redirect to login.php otherwise.
 */
function require_member(): array
{
    session_start_safe();
    if (empty($_SESSION['member_id'])) {
        header('Location: login.php');
        exit;
    }
    return [
        'id'   => (int) $_SESSION['member_id'],
        'name' => $_SESSION['member_name'] ?? 'Member',
    ];
}

/**
 * Require a logged-in staff account with the given role(s).
 * $roles can be 'admin', 'trainer', or ['admin','trainer'].
 */
function require_staff(array|string $roles = ['admin', 'trainer']): array
{
    session_start_safe();
    $roles = (array) $roles;

    if (empty($_SESSION['staff_id']) || !in_array($_SESSION['staff_role'], $roles, true)) {
        header('Location: staff_login.php');
        exit;
    }
    return [
        'id'   => (int) $_SESSION['staff_id'],
        'name' => $_SESSION['staff_username'] ?? 'Staff',
        'role' => $_SESSION['staff_role'],
    ];
}

// -------------------------------------------------------
// Bookings
// -------------------------------------------------------

/**
 * Book a class, or join its waitlist when full. Locks the class row so two
 * requests cannot take the last spot. Returns [flash type, message].
 */
function book_spot(PDO $db, int $classId, int $memberId): array
{
    try {
        $db->beginTransaction();

        $stmt = $db->prepare("SELECT Capacity, StartsAt, StartsAt <= NOW() AS Started FROM class WHERE Class_id = ? FOR UPDATE");
        $stmt->execute([$classId]);
        $class = $stmt->fetch();

        $stmt = $db->prepare("SELECT Booking_id, Status FROM booking WHERE Class_id = ? AND Member_id = ?");
        $stmt->execute([$classId, $memberId]);
        $existing = $stmt->fetch();

        if (!$class || $class['Started']) {
            $db->rollBack();
            return ['error', 'This class is no longer open for booking.'];
        }
        if ($existing && $existing['Status'] !== 'cancelled') {
            $db->rollBack();
            return ['error', 'You already have a booking for this class.'];
        }
        if (!has_membership_on($db, $memberId, $class['StartsAt'])) {
            $db->rollBack();
            return ['error', 'You need a membership that is still valid on the class date. Change or renew your plan first.'];
        }

        $stmt = $db->prepare("SELECT COUNT(*) FROM booking WHERE Class_id = ? AND Status = 'booked'");
        $stmt->execute([$classId]);
        $status = (int)$stmt->fetchColumn() < (int)$class['Capacity'] ? 'booked' : 'waitlisted';

        if ($existing) {
            // One row per member and class, so a cancelled booking is reused.
            $stmt = $db->prepare("UPDATE booking SET Status = ?, BookedAt = NOW() WHERE Booking_id = ?");
            $stmt->execute([$status, $existing['Booking_id']]);
        } else {
            $stmt = $db->prepare("INSERT INTO booking (Class_id, Member_id, BookedAt, Status) VALUES (?, ?, NOW(), ?)");
            $stmt->execute([$classId, $memberId, $status]);
        }
        $db->commit();

        return ['success', $status === 'booked' ? 'Class booked successfully!' : 'Class is full — added to waitlist.'];
    } catch (\Exception $e) {
        $db->rollBack();
        return ['error', 'Booking failed. Please try again.'];
    }
}

/**
 * True if the member has an active membership that has not ended by the class date.
 */
function has_membership_on(PDO $db, int $memberId, string $classStartsAt): bool
{
    $stmt = $db->prepare("SELECT 1 FROM membership WHERE Member_id = ? AND Active = 1 AND EndDate >= DATE(?) LIMIT 1");
    $stmt->execute([$memberId, $classStartsAt]);
    return (bool)$stmt->fetchColumn();
}

/**
 * Move the oldest waitlisted members into free places. Call inside a
 * transaction that holds the lock on the class row.
 */
function promote_waitlist(PDO $db, int $classId): void
{
    $stmt = $db->prepare("SELECT Capacity, StartsAt FROM class WHERE Class_id = ? AND StartsAt > NOW()");
    $stmt->execute([$classId]);
    $class = $stmt->fetch();
    if (!$class) {
        return;
    }

    $stmt = $db->prepare("SELECT COUNT(*) FROM booking WHERE Class_id = ? AND Status = 'booked'");
    $stmt->execute([$classId]);
    $free = (int)$class['Capacity'] - (int)$stmt->fetchColumn();

    $stmt = $db->prepare("SELECT Booking_id, Member_id FROM booking WHERE Class_id = ? AND Status = 'waitlisted' ORDER BY BookedAt, Booking_id");
    $stmt->execute([$classId]);
    $promote = $db->prepare("UPDATE booking SET Status = 'booked' WHERE Booking_id = ?");
    foreach ($stmt->fetchAll() as $waiting) {
        if ($free <= 0) {
            break;
        }
        // Members whose membership has lapsed keep their place in the queue
        if (has_membership_on($db, (int)$waiting['Member_id'], $class['StartsAt'])) {
            $promote->execute([$waiting['Booking_id']]);
            $free--;
        }
    }
}

/**
 * Amount due for a plan's whole term (the annual plan is 12 monthly prices).
 */
function plan_total(array $plan): float
{
    return round((float)$plan['PriceMonthly'] * max(1, (int)round((int)$plan['DurationDays'] / 30)), 2);
}

/**
 * Trainer_id for a trainer's staff username (e.g. "marcus.webb"), or 0.
 */
function trainer_id_for(PDO $db, string $username): int
{
    $stmt = $db->prepare("SELECT Trainer_id FROM trainer WHERE LOWER(REPLACE(Name, ' ', '.')) = LOWER(?) LIMIT 1");
    $stmt->execute([$username]);
    return (int)$stmt->fetchColumn();
}

// -------------------------------------------------------
// Flash messages
// -------------------------------------------------------

function flash_set(string $type, string $msg): void
{
    session_start_safe();
    $_SESSION['flash'] = ['type' => $type, 'msg' => $msg];
}

function flash_get(): ?array
{
    session_start_safe();
    $f = $_SESSION['flash'] ?? null;
    unset($_SESSION['flash']);
    return $f;
}

// -------------------------------------------------------
// HTML layout helpers
// -------------------------------------------------------

function page_head(string $title): void
{
    echo '<!DOCTYPE html>' . "\n";
    echo '<html lang="en">' . "\n";
    echo '<head>' . "\n";
    echo '  <meta charset="UTF-8">' . "\n";
    echo '  <meta name="viewport" content="width=device-width, initial-scale=1">' . "\n";
    echo '  <title>' . e($title) . ' — ' . APP_NAME . '</title>' . "\n";
    echo '  <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css">' . "\n";
    echo '  <link rel="stylesheet" href="styles.css">' . "\n";
    echo '</head>' . "\n";
    echo '<body>' . "\n";
}

function page_nav(bool $staffMode = false): void
{
    session_start_safe();
    $isStaff  = !empty($_SESSION['staff_id']);
    $isMember = !empty($_SESSION['member_id']);
    $role     = $_SESSION['staff_role'] ?? '';

    echo '<nav class="navbar navbar-expand-lg navbar-dark bg-dark mb-4">' . "\n";
    echo '  <div class="container">' . "\n";
    echo '    <a class="navbar-brand fw-bold" href="index.php">🏋️ ' . APP_NAME . '</a>' . "\n";
    echo '    <button class="navbar-toggler" type="button" data-bs-toggle="collapse" data-bs-target="#navMenu">' . "\n";
    echo '      <span class="navbar-toggler-icon"></span>' . "\n";
    echo '    </button>' . "\n";
    echo '    <div class="collapse navbar-collapse" id="navMenu">' . "\n";
    echo '      <ul class="navbar-nav me-auto">' . "\n";
    echo '        <li class="nav-item"><a class="nav-link" href="index.php">Schedule</a></li>' . "\n";

    if ($isMember) {
        echo '        <li class="nav-item"><a class="nav-link" href="my_account.php">My Account</a></li>' . "\n";
    }
    if ($isStaff && $role === 'trainer') {
        echo '        <li class="nav-item"><a class="nav-link" href="trainer_roster.php">My Classes</a></li>' . "\n";
        echo '        <li class="nav-item"><a class="nav-link" href="attendance.php">Attendance</a></li>' . "\n";
    }
    if ($isStaff && $role === 'admin') {
        echo '        <li class="nav-item dropdown">' . "\n";
        echo '          <a class="nav-link dropdown-toggle" href="#" data-bs-toggle="dropdown">Admin</a>' . "\n";
        echo '          <ul class="dropdown-menu">' . "\n";
        echo '            <li><a class="dropdown-item" href="admin_members.php">Members</a></li>' . "\n";
        echo '            <li><a class="dropdown-item" href="admin_classes.php">Classes</a></li>' . "\n";
        echo '            <li><a class="dropdown-item" href="admin_payments.php">Payments</a></li>' . "\n";
        echo '            <li><a class="dropdown-item" href="admin_expiring.php">Expiring Memberships</a></li>' . "\n";
        echo '            <li><a class="dropdown-item" href="revenue.php">Revenue Dashboard</a></li>' . "\n";
        echo '          </ul>' . "\n";
        echo '        </li>' . "\n";
    }

    echo '      </ul>' . "\n";
    echo '      <ul class="navbar-nav">' . "\n";
    if ($isMember) {
        echo '        <li class="nav-item"><span class="nav-link text-light">👤 ' . e($_SESSION['member_name'] ?? '') . '</span></li>' . "\n";
        echo '        <li class="nav-item"><a class="nav-link" href="logout.php">Logout</a></li>' . "\n";
    } elseif ($isStaff) {
        echo '        <li class="nav-item"><span class="nav-link text-light">🔑 ' . e($_SESSION['staff_username'] ?? '') . ' (' . e($role) . ')</span></li>' . "\n";
        echo '        <li class="nav-item"><a class="nav-link" href="logout.php">Logout</a></li>' . "\n";
    } else {
        echo '        <li class="nav-item"><a class="nav-link" href="login.php">Member Login</a></li>' . "\n";
        echo '        <li class="nav-item"><a class="nav-link" href="register.php">Register</a></li>' . "\n";
        echo '        <li class="nav-item"><a class="nav-link" href="staff_login.php">Staff</a></li>' . "\n";
    }
    echo '      </ul>' . "\n";
    echo '    </div>' . "\n";
    echo '  </div>' . "\n";
    echo '</nav>' . "\n";
}

function flash_html(): void
{
    $f = flash_get();
    if ($f === null) {
        return;
    }
    $cls = match($f['type']) {
        'success' => 'alert-success',
        'error'   => 'alert-danger',
        'warning' => 'alert-warning',
        default   => 'alert-info',
    };
    echo '<div class="alert ' . $cls . ' alert-dismissible fade show" role="alert">' . "\n";
    echo '  ' . e($f['msg']) . "\n";
    echo '  <button type="button" class="btn-close" data-bs-dismiss="alert"></button>' . "\n";
    echo '</div>' . "\n";
}

function page_foot(): void
{
    echo '<script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js"></script>' . "\n";
    echo '</body>' . "\n";
    echo '</html>' . "\n";
}
