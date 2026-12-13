<?php

// Scoped DDL only. Administrator password is consumed from stdin, never persisted.
try {
    $secret = rtrim(fgets(STDIN), "\r\n");
    if ($secret === '') {
        throw new RuntimeException('Missing password');
    }$db = new PDO('mysql:host=127.0.0.1;port=3306;dbname=ticketflow;charset=utf8mb4', 'root', $secret, [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
    unset($secret);
    foreach (['ticket_activity', 'security_audit'] as $table) {
        foreach (['UPDATE', 'DELETE'] as $operation) {
            $name = $table.'_no_'.strtolower($operation);
            $check = $db->prepare("SELECT COUNT(*) FROM information_schema.triggers WHERE trigger_schema='ticketflow' AND trigger_name=?");
            $check->execute([$name]);
            if (! $check->fetchColumn()) {
                $db->exec("CREATE TRIGGER `$name` BEFORE $operation ON `$table` FOR EACH ROW SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='History is append-only'");
            }
        }
    }echo "Installed four append-only TicketFlow history guards.\n";
} catch (Throwable $e) {
    fwrite(STDERR, 'History guard setup failed ('.get_class($e).'). No credentials logged.'."\n");
    exit(1);
}
