<?php

namespace Tests\Feature;

use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class NotificationsUnreadTest extends TestCase
{
    use RefreshDatabase;

    public function test_unread_watermark_round_trip(): void
    {
        [$a, $ha] = $this->member('asha');
        [$b, $hb] = $this->member('bina');

        // No watermark yet: nothing is counted, keeping old clients' behaviour.
        $this->getJson('/api/v1/notifications/unread-count', $ha)->assertOk()->assertJsonPath('unread_count', 0);

        $id = $this->postJson('/api/v1/posts', ['body' => 'hello'], $ha)->json('post.public_id');
        $this->postJson("/api/v1/posts/$id/like", [], $hb)->assertOk();

        // Events before the first watermark are not unread.
        $this->getJson('/api/v1/notifications/unread-count', $ha)->assertJsonPath('unread_count', 0);
        $this->getJson('/api/v1/notifications', $ha)->assertJsonPath('unread_count', 0);

        // Opening the notifications screen sets the watermark.
        $this->postJson('/api/v1/notifications/read', [], $ha)->assertOk()->assertJsonPath('unread_count', 0)->assertJsonStructure(['read_at']);

        $this->travel(5)->seconds();
        $this->postJson("/api/v1/posts/$id/comments", ['body' => 'nice'], $hb)->assertCreated();
        $this->postJson('/api/v1/users/asha/follow', [], $hb)->assertOk();
        $this->getJson('/api/v1/notifications/unread-count', $ha)->assertJsonPath('unread_count', 2);
        $this->getJson('/api/v1/notifications', $ha)->assertJsonPath('unread_count', 2);

        // Own actions never count.
        $this->postJson("/api/v1/posts/$id/comments", ['body' => 'self'], $ha)->assertCreated();
        $this->getJson('/api/v1/notifications/unread-count', $ha)->assertJsonPath('unread_count', 2);

        // Marking read clears the badge.
        $this->postJson('/api/v1/notifications/read', [], $ha)->assertJsonPath('unread_count', 0);
        $this->getJson('/api/v1/notifications/unread-count', $ha)->assertJsonPath('unread_count', 0);
    }

    public function test_blocked_actors_do_not_count(): void
    {
        [$a, $ha] = $this->member('asha');
        [$b, $hb] = $this->member('bina');
        $this->postJson('/api/v1/notifications/read', [], $ha)->assertOk();
        $this->postJson('/api/v1/users/asha/block', [], $hb)->assertOk();
        $this->travel(5)->seconds();
        $id = $this->postJson('/api/v1/posts', ['body' => 'hi'], $ha)->json('post.public_id');
        $this->postJson('/api/v1/users/bina/block', [], $ha)->assertOk();
        $this->postJson("/api/v1/posts/$id/like", [], $hb);
        $this->getJson('/api/v1/notifications/unread-count', $ha)->assertJsonPath('unread_count', 0);
    }
}
