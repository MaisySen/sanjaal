<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

/** Pagination stability for the feed endpoint (added with the 2026-12-01 feed index work). */
class FeedRewriteVerificationTest extends TestCase
{
    use RefreshDatabase;

    public function test_http_pagination_is_stable_without_gaps_or_duplicates(): void
    {
        $viewer = User::factory()->create(['auth0_sub' => 'auth0|feedverify']);
        $authors = User::factory()->count(40)->create();
        $now = now();
        for ($i = 0; $i < 64; $i++) {
            DB::table('posts')->insert([
                'public_id' => (string) \Illuminate\Support\Str::uuid(),
                'user_id' => $authors[$i % 40]->id,
                'kind' => $i % 5 === 0 ? 'reel' : 'post',
                'body' => "post $i",
                'created_at' => $now, 'updated_at' => $now,
            ]);
        }
        // Blocks in both directions: those authors' posts must never appear.
        DB::table('blocks')->insert(['blocker_id' => $viewer->id, 'blocked_id' => $authors[1]->id, 'created_at' => $now]);
        DB::table('blocks')->insert(['blocker_id' => $authors[2]->id, 'blocked_id' => $viewer->id, 'created_at' => $now]);

        $h = ['Authorization' => 'Bearer '.$this->token('auth0|feedverify'), 'Accept' => 'application/json'];
        $seen = [];
        $cursor = null;
        $pages = 0;
        do {
            $url = '/api/v1/posts'.($cursor ? '?cursor='.$cursor : '');
            $json = $this->getJson($url, $h)->assertOk()->json();
            foreach ($json['data'] as $item) {
                $this->assertArrayNotHasKey($item['public_id'], $seen, 'duplicate post across pages');
                $seen[$item['public_id']] = true;
            }
            $cursor = $json['next_cursor'];
            $pages++;
            $this->assertLessThan(20, $pages, 'pagination did not terminate');
        } while ($cursor);
        $expected = DB::table('posts')->count() - DB::table('posts')->whereIn('user_id', function ($q) use ($viewer) {
            $q->select('blocked_id')->from('blocks')->where('blocker_id', $viewer->id)
                ->union(DB::query()->select('blocker_id')->from('blocks')->where('blocked_id', $viewer->id));
        })->count();
        $this->assertCount($expected, $seen, 'every visible post appears exactly once');
        // Stable ordering: ids strictly descending in arrival order.
        $order = collect($seen)->keys()->map(fn ($publicId) => DB::table('posts')->where('public_id', $publicId)->value('id'))->all();
        $sorted = $order;
        rsort($sorted);
        $this->assertSame($sorted, $order, 'posts arrive in stable id-desc order');
    }
}
