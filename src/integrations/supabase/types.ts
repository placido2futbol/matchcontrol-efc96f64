export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "14.1"
  }
  public: {
    Tables: {
      callup_players: {
        Row: {
          callup_id: string
          created_at: string
          dorsal: string | null
          id: string
          photo_url: string | null
          player_name: string
          position_order: number
          status: string
        }
        ComputedFields: never
        Insert: {
          callup_id: string
          created_at?: string
          dorsal?: string | null
          id?: string
          photo_url?: string | null
          player_name: string
          position_order?: number
          status?: string
        }
        Update: {
          callup_id?: string
          created_at?: string
          dorsal?: string | null
          id?: string
          photo_url?: string | null
          player_name?: string
          position_order?: number
          status?: string
        }
        Relationships: [
          {
            foreignKeyName: "callup_players_callup_id_fkey"
            columns: ["callup_id"]
            isOneToOne: false
            referencedRelation: "callups"
            referencedColumns: ["id"]
          },
        ]
      }
      callups: {
        Row: {
          callup_location: string | null
          callup_time: string | null
          club_id: string | null
          created_at: string
          id: string
          match_date: string | null
          match_id: string | null
          match_time: string | null
          notes: string | null
          opponent: string
          season: string
          team_id: string | null
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          callup_location?: string | null
          callup_time?: string | null
          club_id?: string | null
          created_at?: string
          id?: string
          match_date?: string | null
          match_id?: string | null
          match_time?: string | null
          notes?: string | null
          opponent?: string
          season?: string
          team_id?: string | null
          updated_at?: string
          user_id: string
        }
        Update: {
          callup_location?: string | null
          callup_time?: string | null
          club_id?: string | null
          created_at?: string
          id?: string
          match_date?: string | null
          match_id?: string | null
          match_time?: string | null
          notes?: string | null
          opponent?: string
          season?: string
          team_id?: string | null
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "callups_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "callups_team_id_fkey"
            columns: ["team_id"]
            isOneToOne: false
            referencedRelation: "teams"
            referencedColumns: ["id"]
          },
        ]
      }
      clubs: {
        Row: {
          archived_at: string | null
          created_at: string
          crest_url: string | null
          fcf_url: string | null
          id: string
          name: string
          name_key: string
          short_name: string | null
          sort_order: number
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          archived_at?: string | null
          created_at?: string
          crest_url?: string | null
          fcf_url?: string | null
          id?: string
          name: string
          name_key: string
          short_name?: string | null
          sort_order?: number
          updated_at?: string
          user_id: string
        }
        Update: {
          archived_at?: string | null
          created_at?: string
          crest_url?: string | null
          fcf_url?: string | null
          id?: string
          name?: string
          name_key?: string
          short_name?: string | null
          sort_order?: number
          updated_at?: string
          user_id?: string
        }
        Relationships: []
      }
      ent_app_settings: {
        Row: {
          app_name: string | null
          created_at: string | null
          id: string
          logo_url: string | null
          primary_color: string | null
        }
        ComputedFields: never
        Insert: {
          app_name?: string | null
          created_at?: string | null
          id?: string
          logo_url?: string | null
          primary_color?: string | null
        }
        Update: {
          app_name?: string | null
          created_at?: string | null
          id?: string
          logo_url?: string | null
          primary_color?: string | null
        }
        Relationships: []
      }
      ent_categories: {
        Row: {
          created_at: string | null
          created_by: string | null
          id: string
          name: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string | null
          created_by?: string | null
          id?: string
          name: string
        }
        Update: {
          created_at?: string | null
          created_by?: string | null
          id?: string
          name?: string
        }
        Relationships: []
      }
      ent_exercises: {
        Row: {
          category_id: string | null
          created_at: string | null
          created_by: string | null
          design_data: Json | null
          dimensions: string | null
          explanation: string | null
          favorite: boolean
          id: string
          image_url: string | null
          instructions: string | null
          material: string | null
          name: string
          objective: string | null
          observations: string | null
          partial_time: string | null
          players: string | null
          repetitions: string | null
          rest_time: string | null
          source_file: string | null
          subcategory_id: string | null
          total_time: string | null
          updated_at: string | null
          video_url: string | null
        }
        ComputedFields: never
        Insert: {
          category_id?: string | null
          created_at?: string | null
          created_by?: string | null
          design_data?: Json | null
          dimensions?: string | null
          explanation?: string | null
          favorite?: boolean
          id?: string
          image_url?: string | null
          instructions?: string | null
          material?: string | null
          name: string
          objective?: string | null
          observations?: string | null
          partial_time?: string | null
          players?: string | null
          repetitions?: string | null
          rest_time?: string | null
          source_file?: string | null
          subcategory_id?: string | null
          total_time?: string | null
          updated_at?: string | null
          video_url?: string | null
        }
        Update: {
          category_id?: string | null
          created_at?: string | null
          created_by?: string | null
          design_data?: Json | null
          dimensions?: string | null
          explanation?: string | null
          favorite?: boolean
          id?: string
          image_url?: string | null
          instructions?: string | null
          material?: string | null
          name?: string
          objective?: string | null
          observations?: string | null
          partial_time?: string | null
          players?: string | null
          repetitions?: string | null
          rest_time?: string | null
          source_file?: string | null
          subcategory_id?: string | null
          total_time?: string | null
          updated_at?: string | null
          video_url?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "ent_exercises_category_id_fkey"
            columns: ["category_id"]
            isOneToOne: false
            referencedRelation: "ent_categories"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "ent_exercises_subcategory_id_fkey"
            columns: ["subcategory_id"]
            isOneToOne: false
            referencedRelation: "ent_subcategories"
            referencedColumns: ["id"]
          },
        ]
      }
      ent_imports: {
        Row: {
          created_at: string | null
          created_by: string | null
          exercises_detected: number | null
          exercises_imported: number | null
          file_type: string | null
          filename: string | null
          id: string
          status: string | null
        }
        ComputedFields: never
        Insert: {
          created_at?: string | null
          created_by?: string | null
          exercises_detected?: number | null
          exercises_imported?: number | null
          file_type?: string | null
          filename?: string | null
          id?: string
          status?: string | null
        }
        Update: {
          created_at?: string | null
          created_by?: string | null
          exercises_detected?: number | null
          exercises_imported?: number | null
          file_type?: string | null
          filename?: string | null
          id?: string
          status?: string | null
        }
        Relationships: []
      }
      ent_profiles: {
        Row: {
          created_at: string | null
          email: string | null
          full_name: string | null
          id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string | null
          email?: string | null
          full_name?: string | null
          id: string
        }
        Update: {
          created_at?: string | null
          email?: string | null
          full_name?: string | null
          id?: string
        }
        Relationships: []
      }
      ent_session_exercises: {
        Row: {
          created_at: string | null
          duration: number | null
          exercise_id: string
          id: string
          observations: string | null
          position: number
          repetitions: string | null
          rest_time: string | null
          series: string | null
          session_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string | null
          duration?: number | null
          exercise_id: string
          id?: string
          observations?: string | null
          position?: number
          repetitions?: string | null
          rest_time?: string | null
          series?: string | null
          session_id: string
        }
        Update: {
          created_at?: string | null
          duration?: number | null
          exercise_id?: string
          id?: string
          observations?: string | null
          position?: number
          repetitions?: string | null
          rest_time?: string | null
          series?: string | null
          session_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "ent_session_exercises_exercise_id_fkey"
            columns: ["exercise_id"]
            isOneToOne: false
            referencedRelation: "ent_exercises"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "ent_session_exercises_session_id_fkey"
            columns: ["session_id"]
            isOneToOne: false
            referencedRelation: "ent_sessions"
            referencedColumns: ["id"]
          },
        ]
      }
      ent_sessions: {
        Row: {
          age_category: string | null
          created_at: string | null
          created_by: string | null
          date: string | null
          id: string
          name: string
          objective: string | null
          observations: string | null
          planned_duration: number | null
          team: string | null
          team_id: string | null
        }
        ComputedFields: never
        Insert: {
          age_category?: string | null
          created_at?: string | null
          created_by?: string | null
          date?: string | null
          id?: string
          name: string
          objective?: string | null
          observations?: string | null
          planned_duration?: number | null
          team?: string | null
          team_id?: string | null
        }
        Update: {
          age_category?: string | null
          created_at?: string | null
          created_by?: string | null
          date?: string | null
          id?: string
          name?: string
          objective?: string | null
          observations?: string | null
          planned_duration?: number | null
          team?: string | null
          team_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "ent_sessions_team_id_fkey"
            columns: ["team_id"]
            isOneToOne: false
            referencedRelation: "ent_teams"
            referencedColumns: ["id"]
          },
        ]
      }
      ent_subcategories: {
        Row: {
          category_id: string
          created_at: string | null
          created_by: string | null
          id: string
          name: string
        }
        ComputedFields: never
        Insert: {
          category_id: string
          created_at?: string | null
          created_by?: string | null
          id?: string
          name: string
        }
        Update: {
          category_id?: string
          created_at?: string | null
          created_by?: string | null
          id?: string
          name?: string
        }
        Relationships: [
          {
            foreignKeyName: "ent_subcategories_category_id_fkey"
            columns: ["category_id"]
            isOneToOne: false
            referencedRelation: "ent_categories"
            referencedColumns: ["id"]
          },
        ]
      }
      ent_teams: {
        Row: {
          category: string | null
          created_at: string | null
          created_by: string | null
          crest_url: string | null
          id: string
          name: string
          primary_color: string | null
          season: string | null
          secondary_color: string | null
        }
        ComputedFields: never
        Insert: {
          category?: string | null
          created_at?: string | null
          created_by?: string | null
          crest_url?: string | null
          id?: string
          name: string
          primary_color?: string | null
          season?: string | null
          secondary_color?: string | null
        }
        Update: {
          category?: string | null
          created_at?: string | null
          created_by?: string | null
          crest_url?: string | null
          id?: string
          name?: string
          primary_color?: string | null
          season?: string | null
          secondary_color?: string | null
        }
        Relationships: []
      }
      ent_user_roles: {
        Row: {
          id: string
          role: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          id?: string
          role: string
          user_id: string
        }
        Update: {
          id?: string
          role?: string
          user_id?: string
        }
        Relationships: []
      }
      fantasy_audit_logs: {
        Row: {
          action: string
          actor: string | null
          club_id: string | null
          created_at: string
          details: Json | null
          id: string
        }
        ComputedFields: never
        Insert: {
          action: string
          actor?: string | null
          club_id?: string | null
          created_at?: string
          details?: Json | null
          id?: string
        }
        Update: {
          action?: string
          actor?: string | null
          club_id?: string | null
          created_at?: string
          details?: Json | null
          id?: string
        }
        Relationships: [
          {
            foreignKeyName: "fantasy_audit_logs_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
        ]
      }
      fantasy_awards: {
        Row: {
          award: string
          club_id: string
          id: string
          player_name: string
          reason: string | null
          round_id: string
          season: string
        }
        ComputedFields: never
        Insert: {
          award: string
          club_id: string
          id?: string
          player_name: string
          reason?: string | null
          round_id: string
          season: string
        }
        Update: {
          award?: string
          club_id?: string
          id?: string
          player_name?: string
          reason?: string | null
          round_id?: string
          season?: string
        }
        Relationships: [
          {
            foreignKeyName: "fantasy_awards_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fantasy_awards_round_id_fkey"
            columns: ["round_id"]
            isOneToOne: false
            referencedRelation: "fantasy_rounds"
            referencedColumns: ["id"]
          },
        ]
      }
      fantasy_badges: {
        Row: {
          club_id: string
          description: string | null
          icon: string | null
          id: string
          key: string
          season: string
          title: string
        }
        ComputedFields: never
        Insert: {
          club_id: string
          description?: string | null
          icon?: string | null
          id?: string
          key: string
          season: string
          title: string
        }
        Update: {
          club_id?: string
          description?: string | null
          icon?: string | null
          id?: string
          key?: string
          season?: string
          title?: string
        }
        Relationships: [
          {
            foreignKeyName: "fantasy_badges_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
        ]
      }
      fantasy_challenge_progress: {
        Row: {
          challenge_id: string
          completed_at: string | null
          id: string
          updated_at: string
          value: number
        }
        ComputedFields: never
        Insert: {
          challenge_id: string
          completed_at?: string | null
          id?: string
          updated_at?: string
          value?: number
        }
        Update: {
          challenge_id?: string
          completed_at?: string | null
          id?: string
          updated_at?: string
          value?: number
        }
        Relationships: [
          {
            foreignKeyName: "fantasy_challenge_progress_challenge_id_fkey"
            columns: ["challenge_id"]
            isOneToOne: true
            referencedRelation: "fantasy_challenges"
            referencedColumns: ["id"]
          },
        ]
      }
      fantasy_challenges: {
        Row: {
          active: boolean
          badge_key: string | null
          club_id: string
          created_at: string
          deadline: string | null
          description: string | null
          id: string
          key: string
          manual_progress: number
          metric: string
          reward_points: number
          season: string
          target: number
          title: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          active?: boolean
          badge_key?: string | null
          club_id: string
          created_at?: string
          deadline?: string | null
          description?: string | null
          id?: string
          key: string
          manual_progress?: number
          metric: string
          reward_points?: number
          season: string
          target: number
          title: string
          user_id?: string
        }
        Update: {
          active?: boolean
          badge_key?: string | null
          club_id?: string
          created_at?: string
          deadline?: string | null
          description?: string | null
          id?: string
          key?: string
          manual_progress?: number
          metric?: string
          reward_points?: number
          season?: string
          target?: number
          title?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "fantasy_challenges_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
        ]
      }
      fantasy_lineup_players: {
        Row: {
          id: string
          is_bench: boolean
          lineup_id: string
          player_name: string
          slot: number
        }
        ComputedFields: never
        Insert: {
          id?: string
          is_bench?: boolean
          lineup_id: string
          player_name: string
          slot: number
        }
        Update: {
          id?: string
          is_bench?: boolean
          lineup_id?: string
          player_name?: string
          slot?: number
        }
        Relationships: [
          {
            foreignKeyName: "fantasy_lineup_players_lineup_id_fkey"
            columns: ["lineup_id"]
            isOneToOne: false
            referencedRelation: "fantasy_lineups"
            referencedColumns: ["id"]
          },
        ]
      }
      fantasy_lineups: {
        Row: {
          access_id: string
          captain: string | null
          id: string
          pred_away: number | null
          pred_home: number | null
          round_id: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          access_id: string
          captain?: string | null
          id?: string
          pred_away?: number | null
          pred_home?: number | null
          round_id: string
          updated_at?: string
        }
        Update: {
          access_id?: string
          captain?: string | null
          id?: string
          pred_away?: number | null
          pred_home?: number | null
          round_id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "fantasy_lineups_access_id_fkey"
            columns: ["access_id"]
            isOneToOne: false
            referencedRelation: "portal_access"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fantasy_lineups_round_id_fkey"
            columns: ["round_id"]
            isOneToOne: false
            referencedRelation: "fantasy_rounds"
            referencedColumns: ["id"]
          },
        ]
      }
      fantasy_manager_scores: {
        Row: {
          access_id: string
          breakdown: NonNullable<Json>
          club_id: string
          id: string
          manager_name: string
          points: number
          round_id: string
          season: string
        }
        ComputedFields: never
        Insert: {
          access_id: string
          breakdown?: NonNullable<Json>
          club_id: string
          id?: string
          manager_name: string
          points?: number
          round_id: string
          season: string
        }
        Update: {
          access_id?: string
          breakdown?: NonNullable<Json>
          club_id?: string
          id?: string
          manager_name?: string
          points?: number
          round_id?: string
          season?: string
        }
        Relationships: [
          {
            foreignKeyName: "fantasy_manager_scores_access_id_fkey"
            columns: ["access_id"]
            isOneToOne: false
            referencedRelation: "portal_access"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fantasy_manager_scores_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fantasy_manager_scores_round_id_fkey"
            columns: ["round_id"]
            isOneToOne: false
            referencedRelation: "fantasy_rounds"
            referencedColumns: ["id"]
          },
        ]
      }
      fantasy_nominations: {
        Row: {
          award: string
          created_at: string
          id: string
          round_id: string
          target_name: string
          voter_id: string
        }
        ComputedFields: never
        Insert: {
          award: string
          created_at?: string
          id?: string
          round_id: string
          target_name: string
          voter_id: string
        }
        Update: {
          award?: string
          created_at?: string
          id?: string
          round_id?: string
          target_name?: string
          voter_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "fantasy_nominations_round_id_fkey"
            columns: ["round_id"]
            isOneToOne: false
            referencedRelation: "fantasy_rounds"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fantasy_nominations_voter_id_fkey"
            columns: ["voter_id"]
            isOneToOne: false
            referencedRelation: "portal_access"
            referencedColumns: ["id"]
          },
        ]
      }
      fantasy_notifications: {
        Row: {
          body: string | null
          club_id: string
          created_at: string
          id: string
          kind: string
          round_id: string | null
          season: string
          target_name: string | null
          title: string
        }
        ComputedFields: never
        Insert: {
          body?: string | null
          club_id: string
          created_at?: string
          id?: string
          kind: string
          round_id?: string | null
          season: string
          target_name?: string | null
          title: string
        }
        Update: {
          body?: string | null
          club_id?: string
          created_at?: string
          id?: string
          kind?: string
          round_id?: string | null
          season?: string
          target_name?: string | null
          title?: string
        }
        Relationships: [
          {
            foreignKeyName: "fantasy_notifications_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fantasy_notifications_round_id_fkey"
            columns: ["round_id"]
            isOneToOne: false
            referencedRelation: "fantasy_rounds"
            referencedColumns: ["id"]
          },
        ]
      }
      fantasy_player_badges: {
        Row: {
          badge_key: string
          club_id: string
          earned_at: string
          id: string
          player_name: string
          round_id: string | null
          season: string
        }
        ComputedFields: never
        Insert: {
          badge_key: string
          club_id: string
          earned_at?: string
          id?: string
          player_name: string
          round_id?: string | null
          season: string
        }
        Update: {
          badge_key?: string
          club_id?: string
          earned_at?: string
          id?: string
          player_name?: string
          round_id?: string | null
          season?: string
        }
        Relationships: [
          {
            foreignKeyName: "fantasy_player_badges_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fantasy_player_badges_round_id_fkey"
            columns: ["round_id"]
            isOneToOne: false
            referencedRelation: "fantasy_rounds"
            referencedColumns: ["id"]
          },
        ]
      }
      fantasy_player_scores: {
        Row: {
          breakdown: NonNullable<Json>
          club_id: string
          id: string
          player_name: string
          points: number
          round_id: string
          season: string
        }
        ComputedFields: never
        Insert: {
          breakdown?: NonNullable<Json>
          club_id: string
          id?: string
          player_name: string
          points?: number
          round_id: string
          season: string
        }
        Update: {
          breakdown?: NonNullable<Json>
          club_id?: string
          id?: string
          player_name?: string
          points?: number
          round_id?: string
          season?: string
        }
        Relationships: [
          {
            foreignKeyName: "fantasy_player_scores_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fantasy_player_scores_round_id_fkey"
            columns: ["round_id"]
            isOneToOne: false
            referencedRelation: "fantasy_rounds"
            referencedColumns: ["id"]
          },
        ]
      }
      fantasy_posts: {
        Row: {
          author_access_id: string | null
          author_name: string
          club_id: string
          created_at: string
          hidden: boolean
          id: string
          kind: string
          photo_url: string | null
          season: string
          target_name: string | null
          template_key: string
        }
        ComputedFields: never
        Insert: {
          author_access_id?: string | null
          author_name: string
          club_id: string
          created_at?: string
          hidden?: boolean
          id?: string
          kind: string
          photo_url?: string | null
          season: string
          target_name?: string | null
          template_key: string
        }
        Update: {
          author_access_id?: string | null
          author_name?: string
          club_id?: string
          created_at?: string
          hidden?: boolean
          id?: string
          kind?: string
          photo_url?: string | null
          season?: string
          target_name?: string | null
          template_key?: string
        }
        Relationships: [
          {
            foreignKeyName: "fantasy_posts_author_access_id_fkey"
            columns: ["author_access_id"]
            isOneToOne: false
            referencedRelation: "portal_access"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fantasy_posts_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
        ]
      }
      fantasy_reactions: {
        Row: {
          access_id: string
          created_at: string
          emoji: string
          id: string
          post_id: string
        }
        ComputedFields: never
        Insert: {
          access_id: string
          created_at?: string
          emoji: string
          id?: string
          post_id: string
        }
        Update: {
          access_id?: string
          created_at?: string
          emoji?: string
          id?: string
          post_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "fantasy_reactions_access_id_fkey"
            columns: ["access_id"]
            isOneToOne: false
            referencedRelation: "portal_access"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fantasy_reactions_post_id_fkey"
            columns: ["post_id"]
            isOneToOne: false
            referencedRelation: "fantasy_posts"
            referencedColumns: ["id"]
          },
        ]
      }
      fantasy_reports: {
        Row: {
          access_id: string
          created_at: string
          id: string
          post_id: string
          reason: string
          resolved: boolean
        }
        ComputedFields: never
        Insert: {
          access_id: string
          created_at?: string
          id?: string
          post_id: string
          reason: string
          resolved?: boolean
        }
        Update: {
          access_id?: string
          created_at?: string
          id?: string
          post_id?: string
          reason?: string
          resolved?: boolean
        }
        Relationships: [
          {
            foreignKeyName: "fantasy_reports_access_id_fkey"
            columns: ["access_id"]
            isOneToOne: false
            referencedRelation: "portal_access"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fantasy_reports_post_id_fkey"
            columns: ["post_id"]
            isOneToOne: false
            referencedRelation: "fantasy_posts"
            referencedColumns: ["id"]
          },
        ]
      }
      fantasy_rounds: {
        Row: {
          club_id: string
          computed_at: string | null
          confirmed: Json | null
          created_at: string
          eligible_voters: string[]
          id: string
          lineup_deadline: string | null
          match_id: string
          number: number | null
          season: string
          status: string
          team_summary: Json | null
          updated_at: string
          user_id: string
          vote_closes_at: string | null
          vote_opens_at: string | null
          fantasy_called_voters: number | null
        }
        ComputedFields: "fantasy_called_voters"
        Insert: {
          club_id: string
          computed_at?: string | null
          confirmed?: Json | null
          created_at?: string
          eligible_voters?: string[]
          id?: string
          lineup_deadline?: string | null
          match_id: string
          number?: number | null
          season: string
          status?: string
          team_summary?: Json | null
          updated_at?: string
          user_id?: string
          vote_closes_at?: string | null
          vote_opens_at?: string | null
        }
        Update: {
          club_id?: string
          computed_at?: string | null
          confirmed?: Json | null
          created_at?: string
          eligible_voters?: string[]
          id?: string
          lineup_deadline?: string | null
          match_id?: string
          number?: number | null
          season?: string
          status?: string
          team_summary?: Json | null
          updated_at?: string
          user_id?: string
          vote_closes_at?: string | null
          vote_opens_at?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "fantasy_rounds_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fantasy_rounds_match_id_fkey"
            columns: ["match_id"]
            isOneToOne: true
            referencedRelation: "matches"
            referencedColumns: ["id"]
          },
        ]
      }
      fantasy_settings: {
        Row: {
          club_id: string
          config: NonNullable<Json>
          enabled: boolean
          id: string
          season: string
          suspended: boolean
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          club_id: string
          config?: NonNullable<Json>
          enabled?: boolean
          id?: string
          season: string
          suspended?: boolean
          updated_at?: string
          user_id?: string
        }
        Update: {
          club_id?: string
          config?: NonNullable<Json>
          enabled?: boolean
          id?: string
          season?: string
          suspended?: boolean
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "fantasy_settings_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
        ]
      }
      fantasy_votes: {
        Row: {
          created_at: string
          id: string
          ratings: NonNullable<Json>
          round_id: string
          target_name: string
          updated_at: string
          voter_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          ratings: NonNullable<Json>
          round_id: string
          target_name: string
          updated_at?: string
          voter_id: string
        }
        Update: {
          created_at?: string
          id?: string
          ratings?: NonNullable<Json>
          round_id?: string
          target_name?: string
          updated_at?: string
          voter_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "fantasy_votes_round_id_fkey"
            columns: ["round_id"]
            isOneToOne: false
            referencedRelation: "fantasy_rounds"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fantasy_votes_voter_id_fkey"
            columns: ["voter_id"]
            isOneToOne: false
            referencedRelation: "portal_access"
            referencedColumns: ["id"]
          },
        ]
      }
      fcf_competitions: {
        Row: {
          club_id: string | null
          competition_id: string | null
          competition_name: string | null
          created_at: string
          discipline_id: string | null
          fcf_season_id: number | null
          group_id: string | null
          group_name: string | null
          id: string
          internal_category: string
          last_checked_at: string | null
          season_label: string
          status: string
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          club_id?: string | null
          competition_id?: string | null
          competition_name?: string | null
          created_at?: string
          discipline_id?: string | null
          fcf_season_id?: number | null
          group_id?: string | null
          group_name?: string | null
          id?: string
          internal_category: string
          last_checked_at?: string | null
          season_label: string
          status?: string
          updated_at?: string
          user_id: string
        }
        Update: {
          club_id?: string | null
          competition_id?: string | null
          competition_name?: string | null
          created_at?: string
          discipline_id?: string | null
          fcf_season_id?: number | null
          group_id?: string | null
          group_name?: string | null
          id?: string
          internal_category?: string
          last_checked_at?: string | null
          season_label?: string
          status?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "fcf_competitions_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
        ]
      }
      formulario_temporada_2026_2027: {
        Row: {
          compromisos_agosto: string | null
          continuar_equipo: string
          created_at: string
          disponible_12_agosto: string
          fecha_incorporacion: string | null
          fecha_nacimiento: string
          id: string
          motivo_no_continuar: string | null
          nombre_completo: string
          observaciones: string | null
          posicion_alternativa: string | null
          posicion_principal: string
          telefono: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          compromisos_agosto?: string | null
          continuar_equipo: string
          created_at?: string
          disponible_12_agosto: string
          fecha_incorporacion?: string | null
          fecha_nacimiento: string
          id?: string
          motivo_no_continuar?: string | null
          nombre_completo: string
          observaciones?: string | null
          posicion_alternativa?: string | null
          posicion_principal: string
          telefono: string
          updated_at?: string
        }
        Update: {
          compromisos_agosto?: string | null
          continuar_equipo?: string
          created_at?: string
          disponible_12_agosto?: string
          fecha_incorporacion?: string | null
          fecha_nacimiento?: string
          id?: string
          motivo_no_continuar?: string | null
          nombre_completo?: string
          observaciones?: string | null
          posicion_alternativa?: string | null
          posicion_principal?: string
          telefono?: string
          updated_at?: string
        }
        Relationships: []
      }
      match_events: {
        Row: {
          created_at: string
          details: string | null
          event_type: string
          id: string
          match_id: string
          minute: number
          player_name: string | null
          team_side: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          details?: string | null
          event_type: string
          id?: string
          match_id: string
          minute?: number
          player_name?: string | null
          team_side: string
        }
        Update: {
          created_at?: string
          details?: string | null
          event_type?: string
          id?: string
          match_id?: string
          minute?: number
          player_name?: string | null
          team_side?: string
        }
        Relationships: [
          {
            foreignKeyName: "match_events_match_id_fkey"
            columns: ["match_id"]
            isOneToOne: false
            referencedRelation: "matches"
            referencedColumns: ["id"]
          },
        ]
      }
      match_players: {
        Row: {
          created_at: string
          dorsal: string | null
          goals: number
          id: string
          is_starter: boolean
          match_id: string
          minutes_played: number
          player_name: string
          red_card: boolean
          team_side: string
          yellow_cards: number
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          dorsal?: string | null
          goals?: number
          id?: string
          is_starter?: boolean
          match_id: string
          minutes_played?: number
          player_name: string
          red_card?: boolean
          team_side: string
          yellow_cards?: number
        }
        Update: {
          created_at?: string
          dorsal?: string | null
          goals?: number
          id?: string
          is_starter?: boolean
          match_id?: string
          minutes_played?: number
          player_name?: string
          red_card?: boolean
          team_side?: string
          yellow_cards?: number
        }
        Relationships: [
          {
            foreignKeyName: "match_players_match_id_fkey"
            columns: ["match_id"]
            isOneToOne: false
            referencedRelation: "matches"
            referencedColumns: ["id"]
          },
        ]
      }
      matches: {
        Row: {
          away_score: number
          away_team_id: string | null
          away_team_name: string
          club_id: string | null
          created_at: string
          halftime_result: string | null
          home_score: number
          home_team_id: string | null
          home_team_name: string
          id: string
          is_friendly: boolean
          match_date: string | null
          match_time: string | null
          season: string
          status: string
          total_seconds: number
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          away_score?: number
          away_team_id?: string | null
          away_team_name?: string
          club_id?: string | null
          created_at?: string
          halftime_result?: string | null
          home_score?: number
          home_team_id?: string | null
          home_team_name?: string
          id?: string
          is_friendly?: boolean
          match_date?: string | null
          match_time?: string | null
          season?: string
          status?: string
          total_seconds?: number
          updated_at?: string
          user_id: string
        }
        Update: {
          away_score?: number
          away_team_id?: string | null
          away_team_name?: string
          club_id?: string | null
          created_at?: string
          halftime_result?: string | null
          home_score?: number
          home_team_id?: string | null
          home_team_name?: string
          id?: string
          is_friendly?: boolean
          match_date?: string | null
          match_time?: string | null
          season?: string
          status?: string
          total_seconds?: number
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "matches_away_team_id_fkey"
            columns: ["away_team_id"]
            isOneToOne: false
            referencedRelation: "teams"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "matches_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "matches_home_team_id_fkey"
            columns: ["home_team_id"]
            isOneToOne: false
            referencedRelation: "teams"
            referencedColumns: ["id"]
          },
        ]
      }
      plan_events: {
        Row: {
          attendance_actual: number | null
          attendance_expected: number | null
          available_dates: string[]
          club_id: string
          created_at: string
          date: string
          duration_min: number | null
          end_date: string | null
          ent_session_id: string | null
          id: string
          intensity: string | null
          kind: string
          match_situations: string | null
          notes: string | null
          objective: string | null
          opponent: string | null
          opponent_level: string | null
          physical: string | null
          plan_key: string | null
          priority: string | null
          reason: string | null
          recovery: string | null
          season: string
          session_type: string | null
          source: string
          start_time: string | null
          status: string
          tactical: string | null
          technical: string | null
          title: string | null
          updated_at: string
          user_id: string
          venue: string | null
        }
        ComputedFields: never
        Insert: {
          attendance_actual?: number | null
          attendance_expected?: number | null
          available_dates?: string[]
          club_id: string
          created_at?: string
          date: string
          duration_min?: number | null
          end_date?: string | null
          ent_session_id?: string | null
          id?: string
          intensity?: string | null
          kind: string
          match_situations?: string | null
          notes?: string | null
          objective?: string | null
          opponent?: string | null
          opponent_level?: string | null
          physical?: string | null
          plan_key?: string | null
          priority?: string | null
          reason?: string | null
          recovery?: string | null
          season: string
          session_type?: string | null
          source?: string
          start_time?: string | null
          status?: string
          tactical?: string | null
          technical?: string | null
          title?: string | null
          updated_at?: string
          user_id?: string
          venue?: string | null
        }
        Update: {
          attendance_actual?: number | null
          attendance_expected?: number | null
          available_dates?: string[]
          club_id?: string
          created_at?: string
          date?: string
          duration_min?: number | null
          end_date?: string | null
          ent_session_id?: string | null
          id?: string
          intensity?: string | null
          kind?: string
          match_situations?: string | null
          notes?: string | null
          objective?: string | null
          opponent?: string | null
          opponent_level?: string | null
          physical?: string | null
          plan_key?: string | null
          priority?: string | null
          reason?: string | null
          recovery?: string | null
          season?: string
          session_type?: string | null
          source?: string
          start_time?: string | null
          status?: string
          tactical?: string | null
          technical?: string | null
          title?: string | null
          updated_at?: string
          user_id?: string
          venue?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "plan_events_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "plan_events_ent_session_id_fkey"
            columns: ["ent_session_id"]
            isOneToOne: false
            referencedRelation: "ent_sessions"
            referencedColumns: ["id"]
          },
        ]
      }
      plan_settings: {
        Row: {
          category: string | null
          club_id: string
          created_at: string
          id: string
          season: string
          squad_size: number | null
          strategy: string
          thresholds: NonNullable<Json>
          training_days: number[]
          training_duration: number
          training_time: string | null
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          category?: string | null
          club_id: string
          created_at?: string
          id?: string
          season: string
          squad_size?: number | null
          strategy?: string
          thresholds?: NonNullable<Json>
          training_days?: number[]
          training_duration?: number
          training_time?: string | null
          updated_at?: string
          user_id?: string
        }
        Update: {
          category?: string | null
          club_id?: string
          created_at?: string
          id?: string
          season?: string
          squad_size?: number | null
          strategy?: string
          thresholds?: NonNullable<Json>
          training_days?: number[]
          training_duration?: number
          training_time?: string | null
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "plan_settings_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
        ]
      }
      players: {
        Row: {
          created_at: string
          dorsal: string | null
          id: string
          name: string
          photo_url: string | null
          team_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          dorsal?: string | null
          id?: string
          name: string
          photo_url?: string | null
          team_id: string
        }
        Update: {
          created_at?: string
          dorsal?: string | null
          id?: string
          name?: string
          photo_url?: string | null
          team_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "players_team_id_fkey"
            columns: ["team_id"]
            isOneToOne: false
            referencedRelation: "teams"
            referencedColumns: ["id"]
          },
        ]
      }
      portal_access: {
        Row: {
          active: boolean
          club_id: string
          created_at: string
          dorsal: string | null
          id: string
          last_seen_at: string | null
          player_id: string | null
          player_name: string
          role: string
          season: string
          team_id: string | null
          token: string
          user_id: string
          fantasy_live_settings: {
            club_id: string
            config: NonNullable<Json>
            enabled: boolean
            id: string
            season: string
            suspended: boolean
            updated_at: string
            user_id: string
          } | null
        }
        ComputedFields: "fantasy_live_settings"
        Insert: {
          active?: boolean
          club_id: string
          created_at?: string
          dorsal?: string | null
          id?: string
          last_seen_at?: string | null
          player_id?: string | null
          player_name: string
          role?: string
          season: string
          team_id?: string | null
          token?: string
          user_id?: string
        }
        Update: {
          active?: boolean
          club_id?: string
          created_at?: string
          dorsal?: string | null
          id?: string
          last_seen_at?: string | null
          player_id?: string | null
          player_name?: string
          role?: string
          season?: string
          team_id?: string | null
          token?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "portal_access_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "portal_access_player_id_fkey"
            columns: ["player_id"]
            isOneToOne: false
            referencedRelation: "players"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "portal_access_team_id_fkey"
            columns: ["team_id"]
            isOneToOne: false
            referencedRelation: "teams"
            referencedColumns: ["id"]
          },
        ]
      }
      portal_devices: {
        Row: {
          access_id: string
          created_at: string
          device_hash: string
          id: string
          last_seen_at: string
        }
        ComputedFields: never
        Insert: {
          access_id: string
          created_at?: string
          device_hash: string
          id?: string
          last_seen_at?: string
        }
        Update: {
          access_id?: string
          created_at?: string
          device_hash?: string
          id?: string
          last_seen_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "portal_devices_access_id_fkey"
            columns: ["access_id"]
            isOneToOne: false
            referencedRelation: "portal_access"
            referencedColumns: ["id"]
          },
        ]
      }
      portal_settings: {
        Row: {
          club_id: string
          id: string
          notice: string | null
          notice_at: string | null
          season: string
          show_callup_list: boolean
          show_lineup: boolean
          show_stats: boolean
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          club_id: string
          id?: string
          notice?: string | null
          notice_at?: string | null
          season: string
          show_callup_list?: boolean
          show_lineup?: boolean
          show_stats?: boolean
          updated_at?: string
          user_id?: string
        }
        Update: {
          club_id?: string
          id?: string
          notice?: string | null
          notice_at?: string | null
          season?: string
          show_callup_list?: boolean
          show_lineup?: boolean
          show_stats?: boolean
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "portal_settings_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
        ]
      }
      portal_shares: {
        Row: {
          club_id: string
          created_at: string
          id: string
          kind: string
          ref_id: string
          season: string
          title: string | null
          user_id: string
        }
        ComputedFields: never
        Insert: {
          club_id: string
          created_at?: string
          id?: string
          kind: string
          ref_id: string
          season: string
          title?: string | null
          user_id?: string
        }
        Update: {
          club_id?: string
          created_at?: string
          id?: string
          kind?: string
          ref_id?: string
          season?: string
          title?: string | null
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "portal_shares_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
        ]
      }
      portal_visits: {
        Row: {
          access_id: string
          id: string
          last_seen_at: string
          seconds: number
          started_at: string
          tab_opens: NonNullable<Json>
          tab_seconds: NonNullable<Json>
        }
        ComputedFields: never
        Insert: {
          access_id: string
          id: string
          last_seen_at?: string
          seconds?: number
          started_at?: string
          tab_opens?: NonNullable<Json>
          tab_seconds?: NonNullable<Json>
        }
        Update: {
          access_id?: string
          id?: string
          last_seen_at?: string
          seconds?: number
          started_at?: string
          tab_opens?: NonNullable<Json>
          tab_seconds?: NonNullable<Json>
        }
        Relationships: [
          {
            foreignKeyName: "portal_visits_access_id_fkey"
            columns: ["access_id"]
            isOneToOne: false
            referencedRelation: "portal_access"
            referencedColumns: ["id"]
          },
        ]
      }
      profiles: {
        Row: {
          avatar_url: string | null
          created_at: string
          display_name: string | null
          id: string
          is_approved: boolean
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          avatar_url?: string | null
          created_at?: string
          display_name?: string | null
          id?: string
          is_approved?: boolean
          updated_at?: string
          user_id: string
        }
        Update: {
          avatar_url?: string | null
          created_at?: string
          display_name?: string | null
          id?: string
          is_approved?: boolean
          updated_at?: string
          user_id?: string
        }
        Relationships: []
      }
      seasons: {
        Row: {
          created_at: string
          fcf_season_id: number | null
          id: string
          is_active: boolean
          is_archived: boolean
          label: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          fcf_season_id?: number | null
          id?: string
          is_active?: boolean
          is_archived?: boolean
          label: string
          updated_at?: string
        }
        Update: {
          created_at?: string
          fcf_season_id?: number | null
          id?: string
          is_active?: boolean
          is_archived?: boolean
          label?: string
          updated_at?: string
        }
        Relationships: []
      }
      session_tasks: {
        Row: {
          created_at: string
          custom_notes: string | null
          id: string
          order_index: number
          session_id: string
          task_id: string | null
          task_snapshot: Json | null
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          custom_notes?: string | null
          id?: string
          order_index?: number
          session_id: string
          task_id?: string | null
          task_snapshot?: Json | null
        }
        Update: {
          created_at?: string
          custom_notes?: string | null
          id?: string
          order_index?: number
          session_id?: string
          task_id?: string | null
          task_snapshot?: Json | null
        }
        Relationships: [
          {
            foreignKeyName: "session_tasks_session_id_fkey"
            columns: ["session_id"]
            isOneToOne: false
            referencedRelation: "training_sessions"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "session_tasks_task_id_fkey"
            columns: ["task_id"]
            isOneToOne: false
            referencedRelation: "training_tasks"
            referencedColumns: ["id"]
          },
        ]
      }
      shared_training_links: {
        Row: {
          created_at: string
          expires_at: string | null
          id: string
          is_public: boolean
          session_id: string
          token: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          expires_at?: string | null
          id?: string
          is_public?: boolean
          session_id: string
          token: string
          user_id: string
        }
        Update: {
          created_at?: string
          expires_at?: string | null
          id?: string
          is_public?: boolean
          session_id?: string
          token?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "shared_training_links_session_id_fkey"
            columns: ["session_id"]
            isOneToOne: false
            referencedRelation: "training_sessions"
            referencedColumns: ["id"]
          },
        ]
      }
      stats_hidden_players: {
        Row: {
          club_id: string
          created_at: string
          id: string
          player_name: string
          season: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          club_id: string
          created_at?: string
          id?: string
          player_name: string
          season: string
          user_id?: string
        }
        Update: {
          club_id?: string
          created_at?: string
          id?: string
          player_name?: string
          season?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "stats_hidden_players_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
        ]
      }
      tactical_boards: {
        Row: {
          club_id: string | null
          created_at: string
          id: string
          name: string
          scenes: NonNullable<Json>
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          club_id?: string | null
          created_at?: string
          id?: string
          name?: string
          scenes?: NonNullable<Json>
          updated_at?: string
          user_id: string
        }
        Update: {
          club_id?: string | null
          created_at?: string
          id?: string
          name?: string
          scenes?: NonNullable<Json>
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "tactical_boards_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
        ]
      }
      teams: {
        Row: {
          club_id: string | null
          created_at: string
          crest_url: string | null
          fcf_url: string | null
          id: string
          kit_html: string | null
          kit_url: string | null
          name: string
          season: string
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          club_id?: string | null
          created_at?: string
          crest_url?: string | null
          fcf_url?: string | null
          id?: string
          kit_html?: string | null
          kit_url?: string | null
          name: string
          season?: string
          updated_at?: string
          user_id: string
        }
        Update: {
          club_id?: string | null
          created_at?: string
          crest_url?: string | null
          fcf_url?: string | null
          id?: string
          kit_html?: string | null
          kit_url?: string | null
          name?: string
          season?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "teams_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
        ]
      }
      training_sessions: {
        Row: {
          category: string | null
          club_id: string | null
          coach: string | null
          created_at: string
          id: string
          is_template: boolean
          microcycle: string | null
          objective: string | null
          season: string | null
          session_date: string | null
          session_number: string | null
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          category?: string | null
          club_id?: string | null
          coach?: string | null
          created_at?: string
          id?: string
          is_template?: boolean
          microcycle?: string | null
          objective?: string | null
          season?: string | null
          session_date?: string | null
          session_number?: string | null
          updated_at?: string
          user_id: string
        }
        Update: {
          category?: string | null
          club_id?: string | null
          coach?: string | null
          created_at?: string
          id?: string
          is_template?: boolean
          microcycle?: string | null
          objective?: string | null
          season?: string | null
          session_date?: string | null
          session_number?: string | null
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "training_sessions_club_id_fkey"
            columns: ["club_id"]
            isOneToOne: false
            referencedRelation: "clubs"
            referencedColumns: ["id"]
          },
        ]
      }
      training_tasks: {
        Row: {
          competitiveness: string | null
          complexity: string | null
          created_at: string
          demand: string | null
          description: string | null
          didactic_form: string | null
          difficulty: string | null
          id: string
          image_url: string | null
          instructions: string | null
          is_favorite: boolean
          material: string | null
          name: string
          partial_time: string | null
          players_count: string | null
          repetitions: string | null
          rest_time: string | null
          space: string | null
          tags: string[]
          task_type: string | null
          theme: string | null
          total_time: string | null
          updated_at: string
          user_id: string
          work_time: string | null
        }
        ComputedFields: never
        Insert: {
          competitiveness?: string | null
          complexity?: string | null
          created_at?: string
          demand?: string | null
          description?: string | null
          didactic_form?: string | null
          difficulty?: string | null
          id?: string
          image_url?: string | null
          instructions?: string | null
          is_favorite?: boolean
          material?: string | null
          name: string
          partial_time?: string | null
          players_count?: string | null
          repetitions?: string | null
          rest_time?: string | null
          space?: string | null
          tags?: string[]
          task_type?: string | null
          theme?: string | null
          total_time?: string | null
          updated_at?: string
          user_id: string
          work_time?: string | null
        }
        Update: {
          competitiveness?: string | null
          complexity?: string | null
          created_at?: string
          demand?: string | null
          description?: string | null
          didactic_form?: string | null
          difficulty?: string | null
          id?: string
          image_url?: string | null
          instructions?: string | null
          is_favorite?: boolean
          material?: string | null
          name?: string
          partial_time?: string | null
          players_count?: string | null
          repetitions?: string | null
          rest_time?: string | null
          space?: string | null
          tags?: string[]
          task_type?: string | null
          theme?: string | null
          total_time?: string | null
          updated_at?: string
          user_id?: string
          work_time?: string | null
        }
        Relationships: []
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      ent_is_admin: { Args: Record<PropertyKey, never>; Returns: boolean }
      fantasy_access: {
        Args: { _token: string }
        Returns: {
          active: boolean
          club_id: string
          created_at: string
          dorsal: string | null
          id: string
          last_seen_at: string | null
          player_id: string | null
          player_name: string
          role: string
          season: string
          team_id: string | null
          token: string
          user_id: string
        }
        SetofOptions: {
          from: "*"
          to: "portal_access"
          isOneToOne: true
          isSetofReturn: false
        }
      }
      fantasy_called_voters: {
        Args: {
          _r: Omit<
            Database["public"]["Tables"]["fantasy_rounds"]["Row"],
            Database["public"]["Tables"]["fantasy_rounds"]["ComputedFields"]
          >
        }
        Returns: number
      }
      fantasy_live_settings: {
        Args: {
          _a: Omit<
            Database["public"]["Tables"]["portal_access"]["Row"],
            Database["public"]["Tables"]["portal_access"]["ComputedFields"]
          >
        }
        Returns: {
          club_id: string
          config: NonNullable<Json>
          enabled: boolean
          id: string
          season: string
          suspended: boolean
          updated_at: string
          user_id: string
        }
        SetofOptions: {
          from: "portal_access"
          to: "fantasy_settings"
          isOneToOne: true
          isSetofReturn: false
        }
      }
      fantasy_owns: { Args: { _club: string }; Returns: boolean }
      fantasy_portal_get: { Args: { _token: string }; Returns: Json }
      fantasy_post: {
        Args: {
          _kind: string
          _target: string
          _template: string
          _token: string
        }
        Returns: Json
      }
      fantasy_publish_round: {
        Args: { _payload: Json; _round: string }
        Returns: Json
      }
      fantasy_purge_votes: {
        Args: { _club: string; _season: string }
        Returns: number
      }
      fantasy_react: {
        Args: { _emoji: string; _post: string; _token: string }
        Returns: Json
      }
      fantasy_report: {
        Args: { _post: string; _reason: string; _token: string }
        Returns: Json
      }
      fantasy_round_callup: {
        Args: { _round: string }
        Returns: {
          dorsal: string
          name: string
          status: string
        }[]
      }
      fantasy_round_voters: { Args: { _round: string }; Returns: string[] }
      fantasy_save_lineup: {
        Args: {
          _captain: string
          _players: Json
          _round: string
          _token: string
        }
        Returns: Json
      }
      fantasy_save_prediction: {
        Args: {
          _away: number
          _home: number
          _mvp: string
          _round: string
          _scorers: Json
          _token: string
        }
        Returns: Json
      }
      fantasy_save_votes: {
        Args: {
          _nominations: Json
          _ratings: Json
          _round: string
          _token: string
        }
        Returns: Json
      }
      fantasy_vote_count: { Args: { _round: string }; Returns: Json }
      fantasy_vote_summary: { Args: { _round: string }; Returns: Json }
      fantasy_voter_kind: {
        Args: {
          _a: Omit<
            Database["public"]["Tables"]["portal_access"]["Row"],
            Database["public"]["Tables"]["portal_access"]["ComputedFields"]
          >
          _r: Omit<
            Database["public"]["Tables"]["fantasy_rounds"]["Row"],
            Database["public"]["Tables"]["fantasy_rounds"]["ComputedFields"]
          >
          _s: Omit<
            Database["public"]["Tables"]["fantasy_settings"]["Row"],
            Database["public"]["Tables"]["fantasy_settings"]["ComputedFields"]
          >
        }
        Returns: string
      }
      get_shared_training_session: { Args: { _token: string }; Returns: Json }
      portal_device_hash: { Args: { _dev: string }; Returns: string }
      portal_get: { Args: { _token: string }; Returns: Json }
      portal_jsonb_add: { Args: { a: Json; b: Json }; Returns: Json }
      portal_norm: { Args: { _s: string }; Returns: string }
      portal_open: { Args: { _token: string }; Returns: Json }
      portal_ping: {
        Args: { _opens: Json; _tabs: Json; _token: string; _visit: string }
        Returns: undefined
      }
      portal_resolve: {
        Args: { _token: string }
        Returns: {
          active: boolean
          club_id: string
          created_at: string
          dorsal: string | null
          id: string
          last_seen_at: string | null
          player_id: string | null
          player_name: string
          role: string
          season: string
          team_id: string | null
          token: string
          user_id: string
        }
        SetofOptions: {
          from: "*"
          to: "portal_access"
          isOneToOne: true
          isSetofReturn: false
        }
      }
      portal_split: {
        Args: { _token: string }
        Returns: Record<string, unknown>
      }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends (DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never) = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends (PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never) = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  public: {
    Enums: {},
  },
} as const
