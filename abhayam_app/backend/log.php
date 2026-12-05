<?php
// ABHAYAM — Live Push Notification Audit Log & Dispatch Monitor
date_default_timezone_set('Asia/Kolkata');
header("Access-Control-Allow-Origin: *");
header("Access-Control-Allow-Methods: GET, POST, OPTIONS");
header("Access-Control-Allow-Headers: Content-Type");

$db_user = "user";
$db_pass = "Abhayam@777";
$db_name = "db";

try {
    $pdo = new PDO("mysql:host=127.0.0.1;dbname=$db_name;charset=utf8mb4", $db_user, $db_pass, [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
        PDO::MYSQL_ATTR_INIT_COMMAND => "SET NAMES utf8mb4"
    ]);
} catch (Exception $e) {
    try {
        $pdo = new PDO("mysql:host=localhost;dbname=$db_name;charset=utf8mb4", $db_user, $db_pass, [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC
        ]);
    } catch (Exception $e2) {
        die("Database connection failed: " . $e2->getMessage());
    }
}

if (file_exists(__DIR__ . '/push/bootstrap.php')) {
    require_once __DIR__ . '/push/bootstrap.php';
} elseif (file_exists(__DIR__ . '/backend/push/bootstrap.php')) {
    require_once __DIR__ . '/backend/push/bootstrap.php';
}

pushSchema($pdo);

// API Handler for AJAX Polling
if (isset($_GET['api'])) {
    header('Content-Type: application/json');
    if ($_GET['api'] === 'logs') {
        $limit = isset($_GET['limit']) ? min((int)$_GET['limit'], 100) : 50;
        $search = $_GET['q'] ?? '';
        
        $sql = "SELECT l.*, p.full_name, p.phone as profile_phone 
                FROM push_logs l 
                LEFT JOIN profiles p ON (p.id = l.target OR p.phone = l.target) ";
        if ($search !== '') {
            $sql .= "WHERE l.target LIKE ? OR l.title LIKE ? OR l.body LIKE ? OR l.event LIKE ? OR p.full_name LIKE ? OR p.phone LIKE ? ";
        }
        $sql .= "ORDER BY l.id DESC LIMIT " . $limit;
        
        $stmt = $pdo->prepare($sql);
        if ($search !== '') {
            $term = "%$search%";
            $stmt->execute([$term, $term, $term, $term, $term, $term]);
        } else {
            $stmt->execute();
        }
        $logs = $stmt->fetchAll();
        
        $total = $pdo->query("SELECT COUNT(*) FROM push_logs")->fetchColumn();
        $accepted = $pdo->query("SELECT COUNT(*) FROM push_logs WHERE status = 'accepted'")->fetchColumn();
        $no_device = $pdo->query("SELECT COUNT(*) FROM push_logs WHERE status = 'not_registered'")->fetchColumn();
        $failed = $pdo->query("SELECT COUNT(*) FROM push_logs WHERE status IN ('failed', 'error')")->fetchColumn();
        
        echo json_encode([
            'success' => true,
            'stats' => [
                'total' => (int)$total,
                'accepted' => (int)$accepted,
                'no_device' => (int)$no_device,
                'failed' => (int)$failed,
            ],
            'logs' => $logs
        ]);
        exit;
    }
    
    if ($_GET['api'] === 'send_test') {
        $target = $_GET['phone'] ?? '9344538722';
        $title = $_GET['title'] ?? '🚨 ABHAYAM Push Test Alert';
        $bodyText = $_GET['body'] ?? 'Live push notification dispatch test at ' . date('h:i:s A');
        
        $res = sendAbhayamFCMNotification($pdo, $target, $title, $bodyText, [
            'event' => 'test_manual_dispatch',
            'triggered_from' => 'log_dashboard',
            'time' => date('Y-m-d H:i:s')
        ]);
        
        echo json_encode([
            'success' => true,
            'fcm_response' => $res,
            'message' => 'FCM Push dispatch triggered and logged!'
        ]);
        exit;
    }
}
?>
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>ABHAYAM — Live Push Notification Audit Log</title>
  <link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700;800&family=JetBrains+Mono:wght@400;500&display=swap" rel="stylesheet">
  <style>
    :root {
      --bg: #0f172a;
      --card: #1e293b;
      --card-border: #334155;
      --text: #f8fafc;
      --text-muted: #94a3b8;
      --accent: #38bdf8;
      --green: #22c55e;
      --yellow: #eab308;
      --red: #ef4444;
      --purple: #a855f7;
    }
    * { box-sizing: border-box; margin: 0; padding: 0; }
    body {
      background-color: var(--bg);
      color: var(--text);
      font-family: 'Inter', sans-serif;
      line-height: 1.5;
      padding: 24px;
    }
    .container { max-width: 1200px; margin: 0 auto; }
    header {
      display: flex;
      justify-content: space-between;
      align-items: center;
      margin-bottom: 24px;
      flex-wrap: wrap;
      gap: 16px;
    }
    .brand { display: flex; align-items: center; gap: 12px; }
    .brand-icon {
      width: 44px; height: 44px; background: #dc2626; border-radius: 12px;
      display: flex; align-items: center; justify-content: center; font-size: 22px; font-weight: bold; color: #fff;
    }
    .brand-title h1 { font-size: 22px; font-weight: 800; letter-spacing: -0.5px; }
    .brand-title p { font-size: 13px; color: var(--text-muted); }
    
    .header-actions { display: flex; align-items: center; gap: 12px; }
    .btn {
      padding: 10px 18px; border-radius: 8px; font-weight: 600; font-size: 13px; border: none; cursor: pointer;
      display: inline-flex; align-items: center; gap: 8px; transition: all 0.2s; text-decoration: none;
    }
    .btn-primary { background: #0284c7; color: #fff; }
    .btn-primary:hover { background: #0369a1; }
    .btn-success { background: #16a34a; color: #fff; }
    .btn-success:hover { background: #15803d; }
    .btn-secondary { background: #334155; color: #fff; }
    .btn-secondary:hover { background: #475569; }
    
    .stats-grid {
      display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 16px; margin-bottom: 24px;
    }
    .stat-card {
      background: var(--card); border: 1px solid var(--card-border); border-radius: 12px; padding: 18px;
    }
    .stat-title { font-size: 12px; font-weight: 600; color: var(--text-muted); text-transform: uppercase; letter-spacing: 0.5px; }
    .stat-val { font-size: 28px; font-weight: 800; margin-top: 6px; }
    .stat-sub { font-size: 11px; color: var(--text-muted); margin-top: 4px; }
    
    .toolbar {
      display: flex; justify-content: space-between; align-items: center; background: var(--card);
      border: 1px solid var(--card-border); border-radius: 12px; padding: 14px 18px; margin-bottom: 20px; gap: 16px; flex-wrap: wrap;
    }
    .search-box { position: relative; flex: 1; min-width: 250px; }
    .search-box input {
      width: 100%; background: #0f172a; border: 1px solid var(--card-border); padding: 10px 14px 10px 38px;
      border-radius: 8px; color: #fff; font-size: 13.5px; outline: none;
    }
    .search-box svg { position: absolute; left: 12px; top: 12px; color: var(--text-muted); width: 16px; height: 16px; }
    
    .table-card {
      background: var(--card); border: 1px solid var(--card-border); border-radius: 12px; overflow: hidden;
      box-shadow: 0 10px 25px -5px rgba(0,0,0,0.3);
    }
    table { width: 100%; border-collapse: collapse; text-align: left; font-size: 13.5px; }
    th {
      background: #0f172a; padding: 14px 16px; font-weight: 600; color: var(--text-muted); font-size: 12px;
      text-transform: uppercase; letter-spacing: 0.5px; border-bottom: 1px solid var(--card-border);
    }
    td { padding: 14px 16px; border-bottom: 1px solid var(--card-border); vertical-align: top; }
    tr:last-child td { border-bottom: none; }
    tr:hover td { background: rgba(255,255,255,0.02); }
    
    .badge {
      display: inline-flex; align-items: center; padding: 4px 10px; border-radius: 20px; font-size: 11px;
      font-weight: 700; text-transform: uppercase; letter-spacing: 0.5px; gap: 5px;
    }
    .badge-accepted { background: rgba(34, 197, 94, 0.15); color: #4ade80; border: 1px solid rgba(34, 197, 94, 0.3); }
    .badge-not_registered { background: rgba(234, 179, 8, 0.15); color: #fde047; border: 1px solid rgba(234, 179, 8, 0.3); }
    .badge-failed, .badge-error { background: rgba(239, 68, 68, 0.15); color: #fca5a5; border: 1px solid rgba(239, 68, 68, 0.3); }
    .badge-deduplicated { background: rgba(168, 85, 247, 0.15); color: #c084fc; border: 1px solid rgba(168, 85, 247, 0.3); }
    
    .event-tag {
      display: inline-block; padding: 3px 8px; background: #334155; border-radius: 6px; font-size: 11px; font-weight: 600; color: #38bdf8;
    }
    .target-box { font-weight: 700; color: #fff; font-size: 14px; }
    .target-sub { font-size: 11px; color: var(--text-muted); }
    .msg-title { font-weight: 700; color: #f8fafc; margin-bottom: 2px; }
    .msg-body { color: var(--text-muted); font-size: 12.5px; }
    .time-cell { white-space: nowrap; font-size: 12px; color: var(--text-muted); }
    
    .json-btn {
      background: none; border: 1px solid var(--card-border); color: var(--text-muted); padding: 4px 8px;
      border-radius: 6px; font-size: 11px; cursor: pointer; font-family: 'JetBrains Mono', monospace; margin-top: 6px;
    }
    .json-btn:hover { color: #fff; background: #334155; }
    pre.json-view {
      background: #090d16; padding: 10px; border-radius: 6px; font-size: 11px; font-family: 'JetBrains Mono', monospace;
      color: #38bdf8; margin-top: 8px; max-width: 350px; overflow-x: auto; display: none; border: 1px solid #1e293b;
    }
    
    .live-dot { width: 8px; height: 8px; background: var(--green); border-radius: 50%; display: inline-block; box-shadow: 0 0 10px var(--green); animation: pulse 2s infinite; }
    @keyframes pulse { 0% { opacity: 1; } 50% { opacity: 0.3; } 100% { opacity: 1; } }
  </style>
</head>
<body>
  <div class="container">
    <header>
      <div class="brand">
        <div class="brand-icon">A</div>
        <div class="brand-title">
          <h1>ABHAYAM Push Monitor</h1>
          <p>Real-Time FCM Push Notification Audit Log & Dispatch Tracker</p>
        </div>
      </div>
      <div class="header-actions">
        <span style="font-size: 12px; color: var(--text-muted); display: flex; align-items: center; gap: 6px;">
          <span class="live-dot"></span> Live Polling Active
        </span>
        <button class="btn btn-success" onclick="sendTestPush('9344538722')">
          🚀 Send Test Push to 9344538722
        </button>
        <button class="btn btn-secondary" onclick="fetchLogs()">
          🔄 Refresh
        </button>
      </div>
    </header>

    <div class="stats-grid">
      <div class="stat-card">
        <div class="stat-title">Total Dispatches</div>
        <div class="stat-val" id="stat-total">0</div>
        <div class="stat-sub">Lifetime logged events</div>
      </div>
      <div class="stat-card">
        <div class="stat-title">Accepted (Delivered)</div>
        <div class="stat-val" style="color: var(--green);" id="stat-accepted">0</div>
        <div class="stat-sub">Handed to Google FCM</div>
      </div>
      <div class="stat-card">
        <div class="stat-title">No Token (Login Req)</div>
        <div class="stat-val" style="color: var(--yellow);" id="stat-nodevice">0</div>
        <div class="stat-sub">User hasn't logged in on APK</div>
      </div>
      <div class="stat-card">
        <div class="stat-title">Failed / Error</div>
        <div class="stat-val" style="color: var(--red);" id="stat-failed">0</div>
        <div class="stat-sub">FCM network/token errors</div>
      </div>
    </div>

    <div class="toolbar">
      <div class="search-box">
        <svg fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M21 21l-6-6m2-5a7 7 0 11-14 0 7 7 0 0114 0z"></path></svg>
        <input type="text" id="search-input" placeholder="Search phone number (9344538722), name, event, title..." oninput="onSearchChange()">
      </div>
      <div style="font-size: 12px; color: var(--text-muted);" id="log-count-text">
        Showing 0 entries
      </div>
    </div>

    <div class="table-card">
      <table>
        <thead>
          <tr>
            <th>Time (IST)</th>
            <th>Target Recipient</th>
            <th>Event & Message</th>
            <th>Devices</th>
            <th>Status</th>
            <th>FCM Response</th>
          </tr>
        </thead>
        <tbody id="logs-tbody">
          <tr>
            <td colspan="6" style="text-align: center; padding: 40px; color: var(--text-muted);">
              Loading push notification audit logs...
            </td>
          </tr>
        </tbody>
      </table>
    </div>
  </div>

  <script>
    let searchTimeout = null;
    
    function fetchLogs() {
      const q = document.getElementById('search-input').value.trim();
      fetch('/log.php?api=logs&q=' + encodeURIComponent(q))
        .then(res => res.json())
        .then(data => {
          if (!data.success) return;
          renderStats(data.stats);
          renderLogs(data.logs);
        })
        .catch(err => console.error('Failed to fetch logs:', err));
    }

    function renderStats(s) {
      document.getElementById('stat-total').innerText = s.total || 0;
      document.getElementById('stat-accepted').innerText = s.accepted || 0;
      document.getElementById('stat-nodevice').innerText = s.no_device || 0;
      document.getElementById('stat-failed').innerText = s.failed || 0;
    }

    function renderLogs(logs) {
      const tbody = document.getElementById('logs-tbody');
      document.getElementById('log-count-text').innerText = `Showing ${logs.length} entries`;
      
      if (!logs || logs.length === 0) {
        tbody.innerHTML = `<tr><td colspan="6" style="text-align: center; padding: 40px; color: var(--text-muted);">No notification logs found. Click "Send Test Push" to dispatch a test notification!</td></tr>`;
        return;
      }

      let html = '';
      logs.forEach(l => {
        const statusClass = 'badge-' + (l.status || 'unknown');
        const badgeText = (l.status === 'accepted') ? 'ACCEPTED ✅' :
                          (l.status === 'not_registered') ? 'NO DEVICE TOKEN ⚠️' :
                          (l.status === 'deduplicated') ? 'DEDUPLICATED 🔵' : (l.status || 'FAILED 🔴').toUpperCase();

        const name = l.full_name ? l.full_name : 'User';
        const phone = l.target;

        html += `
          <tr>
            <td class="time-cell">${l.created_at}</td>
            <td>
              <div class="target-box">${phone}</div>
              <div class="target-sub">${name}</div>
            </td>
            <td>
              <span class="event-tag">${l.event || 'general'}</span>
              <div class="msg-title" style="margin-top:6px;">${escapeHtml(l.title)}</div>
              <div class="msg-body">${escapeHtml(l.body)}</div>
            </td>
            <td>
              <span style="font-weight: 700; color: ${l.devices_found > 0 ? '#4ade80' : '#fde047'}">
                ${l.devices_found} device(s)
              </span>
            </td>
            <td>
              <span class="badge ${statusClass}">${badgeText}</span>
            </td>
            <td>
              <button class="json-btn" onclick="toggleJson(${l.id})">JSON Response</button>
              <pre class="json-view" id="json-${l.id}">${escapeHtml(formatJson(l.fcm_result))}</pre>
            </td>
          </tr>
        `;
      });
      tbody.innerHTML = html;
    }

    function toggleJson(id) {
      const el = document.getElementById('json-' + id);
      if (el) {
        el.style.display = (el.style.display === 'block') ? 'none' : 'block';
      }
    }

    function formatJson(str) {
      try {
        return JSON.stringify(JSON.parse(str), null, 2);
      } catch(_) {
        return str || '{}';
      }
    }

    function escapeHtml(text) {
      if (!text) return '';
      return text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
    }

    function onSearchChange() {
      clearTimeout(searchTimeout);
      searchTimeout = setTimeout(fetchLogs, 300);
    }

    function sendTestPush(phone) {
      if (!confirm('Send live FCM test push notification to ' + phone + '?')) return;
      fetch('/log.php?api=send_test&phone=' + encodeURIComponent(phone))
        .then(res => res.json())
        .then(data => {
          alert('Push dispatch result: ' + JSON.stringify(data.fcm_response));
          fetchLogs();
        })
        .catch(err => alert('Failed to send test push: ' + err));
    }

    fetchLogs();
    setInterval(fetchLogs, 3000);
  </script>
</body>
</html>
