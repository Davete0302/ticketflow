<?php

namespace App\Services\AI;

use Illuminate\Validation\ValidationException;

class Schema
{
    public static function for(string $op, array $m): array
    {
        $str = fn ($max) => ['type' => 'string', 'maxLength' => $max];
        $list = fn ($max, $n) => ['type' => 'array', 'maxItems' => $n, 'items' => ['type' => 'string', 'maxLength' => $max]];
        $citationIds = array_column($m['articles'] ?? [], 'id');
        $citation = ['type' => 'array', 'maxItems' => min(3, count($citationIds)), 'items' => ['type' => 'object', 'properties' => ['id' => ['type' => 'string', ...($citationIds ? ['enum' => $citationIds] : [])], 'version' => ['type' => 'integer', 'minimum' => 1]], 'required' => ['id', 'version'], 'additionalProperties' => false]];
        $properties = match ($op) {
            'classify' => ['ticket_type' => ['type' => 'string', 'enum' => ['internal_it', 'customer_support']], 'category_id' => ['type' => ['string', 'null'], 'enum' => [null, ...($m['categories'] ?? [])]], 'priority' => ['type' => 'string', 'enum' => ['low', 'medium', 'high', 'critical']], 'tags' => $list(40, 6), 'explanation' => $str(800), 'evidence' => $list(200, 3), 'sentiment' => ['type' => 'string', 'enum' => ['positive', 'neutral', 'negative', 'frustrated', 'unclear']], 'urgency' => $list(200, 3)],
            'summary' => ['issue' => $str(600), 'conversation_points' => $list(250, 5), 'troubleshooting' => $list(250, 5), 'current_status' => $str(300), 'outstanding_questions' => $list(250, 4), 'next_steps' => $list(250, 4), 'citations' => $citation],
            'reply' => ['draft' => $str(3000), 'citations' => $citation],
            'routing' => ['routing_id' => ['type' => ['string', 'null'], 'enum' => [null, ...array_column($m['routing'] ?? [], 'id')]], 'explanation' => $str(800)],
            'ask' => ['answer' => $str(2500), 'insufficient_evidence' => ['type' => 'boolean'], 'citations' => $citation],
        };

        return ['type' => 'object', 'properties' => $properties, 'required' => array_keys($properties), 'additionalProperties' => false];
    }

    public static function analysis(array $manifest): array
    {
        $schema = self::for('classify', $manifest);
        $schema['properties']['summary'] = ['type' => 'string', 'maxLength' => 600];
        $schema['properties']['routing_id'] = ['type' => ['string', 'null'], 'enum' => [null, ...array_column($manifest['routing'] ?? [], 'id')]];
        $schema['required'] = array_keys($schema['properties']);
        return $schema;
    }

    public static function validate(mixed $value, array $schema): void
    {
        $types = (array) ($schema['type'] ?? '');
        $type = match (true) {
            is_null($value) => 'null',is_bool($value) => 'boolean',is_int($value) => 'integer',is_string($value) => 'string',is_array($value) && array_is_list($value) => 'array',is_array($value) => 'object',default => 'invalid'
        };
        // PHP decodes empty JSON objects as [], while no result schema has an empty object.
        $ok = in_array($type, $types, true);
        if (isset($schema['enum']) && ! in_array($value, $schema['enum'], true)) {
            $ok = false;
        }
        if (is_string($value) && mb_strlen($value) > ($schema['maxLength'] ?? 4000)) {
            $ok = false;
        }
        if (is_int($value) && $value < ($schema['minimum'] ?? 0)) {
            $ok = false;
        }
        if ($type === 'object') {
            foreach ($schema['required'] ?? [] as $key) {
                if (! array_key_exists($key, $value)) {
                    $ok = false;
                }
            }foreach ($value as $key => $v) {
                if (! isset($schema['properties'][$key])) {
                    $ok = false;

                    continue;
                }self::validate($v, $schema['properties'][$key]);
            }
        }
        if ($type === 'array') {
            if (count($value) > ($schema['maxItems'] ?? 20)) {
                $ok = false;
            }foreach ($value as $v) {
                self::validate($v, $schema['items']);
            }
        }
        if (! $ok) {
            throw ValidationException::withMessages(['result' => 'Invalid structured AI output.']);
        }
    }
}
