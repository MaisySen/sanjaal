<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

// Additive read-path indexes for the feed query (2026-12-01 feed DB plan, item 1).
// Reverse/complement composites the feed's correlated checks need:
// - follows(followee_id, follower_id): reverse follow lookup in can-comment and Following scope
// - blocks(blocked_id, blocker_id): the block check runs in both directions per row
// - bookmarks(post_id, user_id): the per-post saved check correlates on post_id
// - posts(kind, id desc): feed filters by kind and cursor-paginates on id desc
// Production note: on a large live table, create these CONCURRENTLY out of band instead.
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('follows', function (Blueprint $table) {
            $table->index(['followee_id', 'follower_id'], 'follows_followee_follower_index');
        });
        Schema::table('blocks', function (Blueprint $table) {
            $table->index(['blocked_id', 'blocker_id'], 'blocks_blocked_blocker_index');
        });
        Schema::table('bookmarks', function (Blueprint $table) {
            $table->index(['post_id', 'user_id'], 'bookmarks_post_user_index');
        });
        Schema::table('posts', function (Blueprint $table) {
            $table->index(['kind', 'id'], 'posts_kind_id_index');
        });
    }

    public function down(): void
    {
        Schema::table('follows', function (Blueprint $table) {
            $table->dropIndex('follows_followee_follower_index');
        });
        Schema::table('blocks', function (Blueprint $table) {
            $table->dropIndex('blocks_blocked_blocker_index');
        });
        Schema::table('bookmarks', function (Blueprint $table) {
            $table->dropIndex('bookmarks_post_user_index');
        });
        Schema::table('posts', function (Blueprint $table) {
            $table->dropIndex('posts_kind_id_index');
        });
    }
};
