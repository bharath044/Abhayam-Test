<?php
// ABHAYAM · Native Hostinger PHP + MySQL REST API Backend
date_default_timezone_set('UTC');
header("Access-Control-Allow-Origin: *");
header("Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS");
header("Access-Control-Allow-Headers: Content-Type, Authorization, X-Requested-With");
header("Content-Type: application/json; charset=UTF-8");

$db_host = "localhost";
$db_user = "u846163676_App";
$db_pass = "Abhayam@777";
$db_name = "u846163676_Abhayam";

try {
    $pdo = new PDO("mysql:host=$db_host;dbname=$db_name;charset=utf8mb4", $db_user, $db_pass, [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC
    ]);
    
    // Set connection timezone to UTC to keep timestamps timezone-independent
    $pdo->exec("SET time_zone = '+00:00'");
    
    // Add password column
    try {
        $pdo->exec("ALTER TABLE profiles ADD COLUMN password VARCHAR(255) DEFAULT '123456'");
        $msg = "ALTER TABLE profiles executed successfully.";
    } catch (Exception $e) {
        $msg = "ALTER TABLE profiles failed or column already exists: " . $e->getMessage();
    }

    // Print columns of profiles table
    $stmt = $pdo->query("DESCRIBE profiles");
    $columns = $stmt->fetchAll();
    echo json_encode(["status" => "diagnostic", "msg" => $msg, "columns" => $columns]);
    exit();
} catch (PDOException $e) {
    echo json_encode(["error" => "Database connection failed: " . $e->getMessage()]);
    exit();
}
