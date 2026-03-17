/**
 * Firebase Cloud Functions for STEAMflow
 * 
 * Functions:
 * - cleanupUnverifiedAccounts: Scheduled function that deletes unverified accounts
 *   older than 10 minutes to prevent email/username squatting
 * - cleanupInactiveAnonymousAccounts: Scheduled function that deletes anonymous accounts
 *   inactive for more than 24 hours
 * - deleteExpiredAccount: Callable function to immediately delete an expired unverified account
 * - onUserDocumentDeleted: Firestore trigger that automatically cleans up all user data 
 *   (subcollections, username, email reservations) when a user document is deleted
 */

const { initializeApp } = require("firebase-admin/app");
const { getAuth } = require("firebase-admin/auth");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");
const { getStorage } = require("firebase-admin/storage");
const { onSchedule } = require("firebase-functions/v2/scheduler");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { onDocumentDeleted } = require("firebase-functions/v2/firestore");
const { logger } = require("firebase-functions");

// Initialize Firebase Admin
initializeApp();

const db = getFirestore();
const auth = getAuth();

// Configuration
const VERIFICATION_TIMEOUT_MINUTES = 10; // Time to verify email before account is deleted
const ANONYMOUS_INACTIVE_HOURS = 24; // Hours of inactivity before anonymous account is deleted

/**
 * Delete an expired unverified account immediately
 * Called by the app when the verification timer expires
 */
exports.deleteExpiredAccount = onCall(
  {
    memory: "256MiB",
  },
  async (request) => {
    const uid = request.auth?.uid;
    
    if (!uid) {
      throw new HttpsError("unauthenticated", "Must be logged in");
    }

    logger.info(`Deleting expired unverified account: ${uid}`);

    try {
      // Get the user's auth record to check verification status
      const authUser = await auth.getUser(uid);
      
      // Safety check: only delete if email is NOT verified
      if (authUser.emailVerified) {
        throw new HttpsError(
          "failed-precondition",
          "Cannot delete a verified account this way"
        );
      }

      // Get user data for cleanup
      const userDoc = await db.doc(`users/${uid}`).get();
      const userData = userDoc.data();

      if (userData) {
        const email = userData.email;
        const username = userData.username;

        // Delete email reservation
        if (email) {
          const emailHash = hashEmail(email);
          await db.doc(`emails/${emailHash}`).delete();
          logger.info(`Deleted email reservation: ${emailHash}`);
        }

        // Delete username reservation
        if (username) {
          await db.doc(`usernames/${username}`).delete();
          logger.info(`Deleted username reservation: ${username}`);
        }

        // Delete user document and subcollections
        await deleteUserDocument(uid);
        logger.info(`Deleted user document: ${uid}`);
      }

      // Delete Firebase Auth user
      await auth.deleteUser(uid);
      logger.info(`Deleted Auth user: ${uid}`);

      return { success: true, message: "Account deleted" };
    } catch (error) {
      logger.error(`Failed to delete expired account ${uid}:`, error);
      
      if (error instanceof HttpsError) {
        throw error;
      }
      
      throw new HttpsError("internal", "Failed to delete account");
    }
  }
);

/**
 * Cleanup unverified accounts that have expired
 * Runs every 5 minutes
 * 
 * This prevents email/username squatting by removing accounts where:
 * - Email was never verified
 * - Account has passed its verificationExpiresAt time OR is older than 10 minutes
 * 
 * Handles both:
 * - New registrations (uses createdAt)
 * - Upgraded anonymous accounts (uses verificationExpiresAt)
 * 
 * Cleans up:
 * - Firebase Auth user
 * - /users/{uid} document
 * - /emails/{emailHash} document  
 * - /usernames/{username} document
 */
exports.cleanupUnverifiedAccounts = onSchedule(
  {
    schedule: "every 5 minutes",
    timeZone: "UTC",
    retryCount: 3,
    memory: "256MiB",
  },
  async (event) => {
    logger.info("Starting cleanup of unverified accounts...");

    const now = new Date();
    const cutoffTime = new Date();
    cutoffTime.setMinutes(cutoffTime.getMinutes() - VERIFICATION_TIMEOUT_MINUTES);

    let deletedCount = 0;
    let errorCount = 0;

    try {
      // Query 1: Unverified accounts with verificationExpiresAt in the past
      // This handles upgraded anonymous accounts
      const expiredByTimestampSnapshot = await db
        .collection("users")
        .where("emailVerified", "==", false)
        .where("isAnonymous", "==", false)
        .where("verificationExpiresAt", "<", now)
        .limit(100)
        .get();

      logger.info(`Found ${expiredByTimestampSnapshot.size} accounts expired by verificationExpiresAt`);

      // Query 2: Unverified accounts older than cutoff without verificationExpiresAt
      // This handles legacy accounts or accounts without the expiry field
      const expiredByAgeSnapshot = await db
        .collection("users")
        .where("emailVerified", "==", false)
        .where("isAnonymous", "==", false)
        .where("createdAt", "<", cutoffTime)
        .limit(100)
        .get();

      logger.info(`Found ${expiredByAgeSnapshot.size} accounts expired by age`);

      // Combine and dedupe
      const accountsToDelete = new Map();
      
      for (const doc of expiredByTimestampSnapshot.docs) {
        accountsToDelete.set(doc.id, doc);
      }
      
      for (const doc of expiredByAgeSnapshot.docs) {
        // Only add if not already in the map and doesn't have a verificationExpiresAt in the future
        if (!accountsToDelete.has(doc.id)) {
          const data = doc.data();
          // Skip if this account has a valid verificationExpiresAt in the future
          if (data.verificationExpiresAt && data.verificationExpiresAt.toDate() > now) {
            continue;
          }
          accountsToDelete.set(doc.id, doc);
        }
      }

      logger.info(`Total unique accounts to delete: ${accountsToDelete.size}`);

      for (const [uid, userDoc] of accountsToDelete) {
        const userData = userDoc.data();

        try {
          const email = userData.email;
          const username = userData.username;

          logger.info(`Cleaning up unverified account: ${uid} (${email})`);

          // 1. Delete Firebase Auth user
          try {
            await auth.deleteUser(uid);
            logger.info(`Deleted Auth user: ${uid}`);
          } catch (authError) {
            if (authError.code !== "auth/user-not-found") {
              throw authError;
            }
            logger.warn(`Auth user ${uid} already deleted`);
          }

          // 2. Delete email reservation
          if (email) {
            const emailHash = hashEmail(email);
            await db.doc(`emails/${emailHash}`).delete();
            logger.info(`Deleted email reservation: ${emailHash}`);
          }

          // 3. Delete username reservation
          if (username) {
            await db.doc(`usernames/${username}`).delete();
            logger.info(`Deleted username reservation: ${username}`);
          }

          // 4. Delete user document and subcollections
          await deleteUserDocument(uid);
          logger.info(`Deleted user document: ${uid}`);

          deletedCount++;
        } catch (error) {
          logger.error(`Failed to cleanup user ${uid}:`, error);
          errorCount++;
        }
      }

      logger.info(
        `Unverified accounts cleanup complete. Deleted: ${deletedCount}, Errors: ${errorCount}`
      );

      return { deleted: deletedCount, errors: errorCount };
    } catch (error) {
      logger.error("Unverified accounts cleanup job failed:", error);
      throw error;
    }
  }
);

/**
 * Cleanup inactive anonymous accounts
 * Runs every hour
 * 
 * Deletes anonymous accounts that haven't been active for 24 hours
 * 
 * Cleans up:
 * - Firebase Auth user
 * - /users/{uid} document and all subcollections
 */
exports.cleanupInactiveAnonymousAccounts = onSchedule(
  {
    schedule: "every 1 hours",
    timeZone: "UTC",
    retryCount: 3,
    memory: "256MiB",
  },
  async (event) => {
    logger.info("Starting cleanup of inactive anonymous accounts...");

    const cutoffTime = new Date();
    cutoffTime.setHours(cutoffTime.getHours() - ANONYMOUS_INACTIVE_HOURS);

    let deletedCount = 0;
    let errorCount = 0;

    try {
      // Query anonymous accounts with lastActiveAt older than cutoff
      const inactiveByLastActiveSnapshot = await db
        .collection("users")
        .where("isAnonymous", "==", true)
        .where("lastActiveAt", "<", cutoffTime)
        .limit(100)
        .get();

      logger.info(`Found ${inactiveByLastActiveSnapshot.size} anonymous accounts inactive by lastActiveAt`);

      // Also query anonymous accounts without lastActiveAt but old createdAt
      // This handles legacy anonymous accounts that don't have lastActiveAt
      const inactiveByCreatedAtSnapshot = await db
        .collection("users")
        .where("isAnonymous", "==", true)
        .where("createdAt", "<", cutoffTime)
        .limit(100)
        .get();

      logger.info(`Found ${inactiveByCreatedAtSnapshot.size} anonymous accounts old by createdAt`);

      // Combine and dedupe
      const accountsToDelete = new Map();
      
      for (const doc of inactiveByLastActiveSnapshot.docs) {
        accountsToDelete.set(doc.id, doc);
      }
      
      for (const doc of inactiveByCreatedAtSnapshot.docs) {
        if (!accountsToDelete.has(doc.id)) {
          const data = doc.data();
          // Skip if this account has a recent lastActiveAt
          if (data.lastActiveAt && data.lastActiveAt.toDate() > cutoffTime) {
            continue;
          }
          accountsToDelete.set(doc.id, doc);
        }
      }

      logger.info(`Total unique anonymous accounts to delete: ${accountsToDelete.size}`);

      for (const [uid, userDoc] of accountsToDelete) {
        try {
          logger.info(`Cleaning up inactive anonymous account: ${uid}`);

          // 1. Delete Firebase Auth user
          try {
            await auth.deleteUser(uid);
            logger.info(`Deleted Auth user: ${uid}`);
          } catch (authError) {
            if (authError.code !== "auth/user-not-found") {
              throw authError;
            }
            logger.warn(`Auth user ${uid} already deleted`);
          }

          // 2. Delete user document and subcollections
          // Anonymous accounts don't have email or username reservations
          await deleteUserDocument(uid);
          logger.info(`Deleted user document: ${uid}`);

          deletedCount++;
        } catch (error) {
          logger.error(`Failed to cleanup anonymous user ${uid}:`, error);
          errorCount++;
        }
      }

      logger.info(
        `Anonymous accounts cleanup complete. Deleted: ${deletedCount}, Errors: ${errorCount}`
      );

      return { deleted: deletedCount, errors: errorCount };
    } catch (error) {
      logger.error("Anonymous accounts cleanup job failed:", error);
      throw error;
    }
  }
);

/**
 * Hash email to create Firestore document ID
 * Must match the hashing in auth_service.dart
 */
function hashEmail(email) {
  const normalizedEmail = email.trim().toLowerCase();
  return normalizedEmail
    .replace(/@/g, "_at_")
    .replace(/\./g, "_dot_")
    .replace(/\+/g, "_plus_");
}

/**
 * Delete user document and all subcollections
 */
async function deleteUserDocument(uid) {
  const userRef = db.doc(`users/${uid}`);

  // Delete subcollections
  const subcollections = [
    "recordings",
    "game_sessions",
    "game_progress",
    "settings",
    "learning_progress",
    "ai_data",
    "sound_presets",
  ];

  for (const subcollection of subcollections) {
    const snapshot = await userRef.collection(subcollection).get();
    const batch = db.batch();
    snapshot.docs.forEach((doc) => batch.delete(doc.ref));
    if (snapshot.size > 0) {
      await batch.commit();
      logger.info(`Deleted ${snapshot.size} docs from ${subcollection}`);
    }
  }

  // Delete user document
  await userRef.delete();
}

// ============================================================================
// FIRESTORE TRIGGERS - AUTOMATIC USER DATA CLEANUP
// ============================================================================

/**
 * Automatically clean up all associated user data when a user document is deleted
 * 
 * This Firestore trigger runs when ANY user document is deleted (from any source):
 * - User deletes their own account from the app
 * - Admin deletes user from Firebase Console
 * - Cleanup functions delete expired accounts
 * - Any other deletion method
 * 
 * It cleans up:
 * - All subcollections (recordings, game_sessions, settings, etc.)
 * - Username reservation in /usernames collection
 * - Email reservation in /emails collection
 * 
 * Note: The actual subcollection data and reservations are cleaned AFTER the 
 * user document is deleted. Firebase Auth user should be deleted separately.
 */
exports.onUserDocumentDeleted = onDocumentDeleted(
  {
    document: "users/{userId}",
    memory: "256MiB",
  },
  async (event) => {
    const uid = event.params.userId;
    const deletedData = event.data?.data();

    logger.info(`Firestore trigger: User document deleted for ${uid}`);

    try {
      // 1. Delete username reservation if exists
      if (deletedData?.username) {
        try {
          await db.doc(`usernames/${deletedData.username}`).delete();
          logger.info(`Deleted username reservation: ${deletedData.username}`);
        } catch (e) {
          logger.warn(`Username cleanup failed: ${e.message}`);
        }
      }

      // 2. Delete email reservation if exists
      if (deletedData?.email) {
        try {
          const emailHash = hashEmail(deletedData.email);
          await db.doc(`emails/${emailHash}`).delete();
          logger.info(`Deleted email reservation: ${emailHash}`);
        } catch (e) {
          logger.warn(`Email cleanup failed: ${e.message}`);
        }
      }

      // 3. Delete ALL subcollections
      // Extended list includes all possible user data subcollections
      const subcollections = [
        "recordings",
        "game_sessions",
        "game_progress",
        "settings",
        "learning_progress",
        "ai_data",
        "sound_presets",
        "ai_usage",       // Daily AI usage tracking
        "insights",       // Generated learning insights
        "weekly_reports", // Weekly progress reports
      ];

      const userRef = db.doc(`users/${uid}`);

      for (const subcollection of subcollections) {
        try {
          const snapshot = await userRef.collection(subcollection).get();
          if (snapshot.size > 0) {
            // Use batched deletes (max 500 per batch)
            const batches = [];
            let batch = db.batch();
            let count = 0;

            for (const doc of snapshot.docs) {
              batch.delete(doc.ref);
              count++;
              if (count >= 500) {
                batches.push(batch.commit());
                batch = db.batch();
                count = 0;
              }
            }

            if (count > 0) {
              batches.push(batch.commit());
            }

            await Promise.all(batches);
            logger.info(`Deleted ${snapshot.size} docs from users/${uid}/${subcollection}`);
          }
        } catch (e) {
          logger.warn(`Failed to delete ${subcollection}: ${e.message}`);
        }
      }

      logger.info(`Successfully cleaned up all data for user ${uid}`);

    } catch (error) {
      logger.error(`Error cleaning up user ${uid}:`, error);
      // Don't throw - the user document is already deleted, we just log the cleanup failure
    }
  }
);

// ============================================================================
// BLAZE PLAN FEATURES - AI ASSISTANT, ANALYTICS, AND MORE
// ============================================================================

/**
 * Secure AI Chat Endpoint
 * Proxies requests to OpenAI API, keeping API key secure on server
 * Includes rate limiting and usage tracking per user
 */
exports.aiChat = onCall(
  {
    memory: "256MiB",  // Reduced memory = faster cold starts
    timeoutSeconds: 30,
    // Keep 1 instance always warm (reduces cold starts, costs ~$5/month)
    minInstances: 1,
    // Enable CORS for web
    cors: true,
    // Access the secret
    secrets: ["OPENAI_API_KEY"],
  },
  async (request) => {
    const uid = request.auth?.uid;
    
    if (!uid) {
      throw new HttpsError("unauthenticated", "Must be logged in to use AI assistant");
    }

    const { messages, context } = request.data;

    if (!messages || !Array.isArray(messages)) {
      throw new HttpsError("invalid-argument", "Messages array is required");
    }

    // Rate limiting: Check user's AI usage today
    const today = new Date().toISOString().split('T')[0];
    const usageRef = db.doc(`users/${uid}/ai_usage/${today}`);
    const usageDoc = await usageRef.get();
    const usageData = usageDoc.data() || { count: 0, tokens: 0 };

    // Free tier: 50 requests/day, Premium: unlimited (you can adjust)
    const userDoc = await db.doc(`users/${uid}`).get();
    const isPremium = userDoc.data()?.isPremium === true;
    const dailyLimit = isPremium ? 500 : 50;

    if (usageData.count >= dailyLimit) {
      throw new HttpsError(
        "resource-exhausted",
        `Daily AI limit reached (${dailyLimit} requests). Upgrade to premium for more!`
      );
    }

    try {
      // Get OpenAI API key from environment (set via firebase functions:config:set)
      const openaiKey = process.env.OPENAI_API_KEY;
      
      if (!openaiKey) {
        logger.error("OpenAI API key not configured");
        throw new HttpsError("internal", "AI service not configured");
      }

      const response = await fetch("https://api.openai.com/v1/chat/completions", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Authorization": `Bearer ${openaiKey}`,
        },
        body: JSON.stringify({
          model: "gpt-4o",
          messages: messages,
          max_tokens: 1000,
          temperature: 0.7,
        }),
      });

      if (!response.ok) {
        const errorData = await response.json();
        logger.error("OpenAI API error:", errorData);
        throw new HttpsError("internal", "AI service error");
      }

      const data = await response.json();
      const tokensUsed = data.usage?.total_tokens || 0;

      // Update usage tracking
      await usageRef.set({
        count: FieldValue.increment(1),
        tokens: FieldValue.increment(tokensUsed),
        lastUsed: new Date(),
      }, { merge: true });

      // Log for analytics
      logger.info(`AI chat for user ${uid}: ${tokensUsed} tokens used`);

      return {
        response: data.choices[0]?.message?.content || "",
        tokensUsed: tokensUsed,
        remainingToday: dailyLimit - usageData.count - 1,
      };
    } catch (error) {
      if (error instanceof HttpsError) throw error;
      logger.error("AI chat error:", error);
      throw new HttpsError("internal", "Failed to process AI request");
    }
  }
);

/**
 * Generate an image for exercise animations (any object/scene the user describes).
 * Uses OpenAI DALL·E 2, uploads to Storage, returns a long-lived URL.
 * Counts against the same daily AI usage limit as aiChat.
 */
exports.generateAnimationImage = onCall(
  {
    memory: "512MiB",
    timeoutSeconds: 60,
    secrets: ["OPENAI_API_KEY"],
  },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError("unauthenticated", "Must be logged in");
    }

    const { prompt } = request.data || {};
    if (!prompt || typeof prompt !== "string" || prompt.trim().length === 0) {
      throw new HttpsError("invalid-argument", "prompt is required");
    }

    const trimmedPrompt = prompt.trim();
    if (trimmedPrompt.length > 1000) {
      throw new HttpsError("invalid-argument", "prompt too long");
    }

    // Reuse same rate limit as AI chat
    const today = new Date().toISOString().split("T")[0];
    const usageRef = db.doc(`users/${uid}/ai_usage/${today}`);
    const usageDoc = await usageRef.get();
    const usageData = usageDoc.data() || { count: 0 };
    const userDoc = await db.doc(`users/${uid}`).get();
    const isPremium = userDoc.data()?.isPremium === true;
    const dailyLimit = isPremium ? 500 : 50;
    if (usageData.count >= dailyLimit) {
      throw new HttpsError(
        "resource-exhausted",
        `Daily AI limit reached (${dailyLimit}). Upgrade to premium for more!`
      );
    }

    const openaiKey = process.env.OPENAI_API_KEY;
    if (!openaiKey) {
      logger.error("OpenAI API key not configured");
      throw new HttpsError("internal", "Image generation not configured");
    }

    try {
      // Generate image with DALL·E 2 (cheaper, fast)
      const imageRes = await fetch("https://api.openai.com/v1/images/generations", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${openaiKey}`,
        },
        body: JSON.stringify({
          model: "dall-e-2",
          prompt: `Clear, educational illustration. Simple and understandable. No text in the image. ${trimmedPrompt}`,
          n: 1,
          size: "512x512",
          response_format: "url",
        }),
      });

      if (!imageRes.ok) {
        const err = await imageRes.text();
        logger.error("OpenAI images API error:", err);
        throw new HttpsError("internal", "Image generation failed");
      }

      const imageData = await imageRes.json();
      const imageUrl = imageData.data?.[0]?.url;
      if (!imageUrl) {
        throw new HttpsError("internal", "No image URL in response");
      }

      // Fetch image bytes and upload to Storage so URL is long-lived
      const imageBuffer = await fetch(imageUrl).then((r) => r.arrayBuffer());
      const buffer = Buffer.from(imageBuffer);

      const bucket = getStorage().bucket();
      const imageId = `${Date.now()}-${Math.random().toString(36).slice(2, 10)}`;
      const filePath = `users/${uid}/animation_images/${imageId}.png`;
      const file = bucket.file(filePath);
      await file.save(buffer, {
        metadata: { contentType: "image/png" },
      });

      // Signed URL valid 1 year so the app can display the image
      const [signedUrl] = await file.getSignedUrl({
        action: "read",
        expires: Date.now() + 365 * 24 * 60 * 60 * 1000,
      });

      // Count as one AI request
      await usageRef.set(
        {
          count: FieldValue.increment(1),
          tokens: FieldValue.increment(0),
          lastUsed: new Date(),
        },
        { merge: true }
      );

      logger.info(`Generated animation image for user ${uid}: ${filePath}`);

      return { imageUrl: signedUrl };
    } catch (error) {
      if (error instanceof HttpsError) throw error;
      logger.error("generateAnimationImage error:", error);
      throw new HttpsError("internal", "Failed to generate image");
    }
  }
);

/**
 * Generate Learning Insights
 * Analyzes user's learning progress and generates personalized recommendations
 * Runs on-demand or scheduled weekly
 */
exports.generateLearningInsights = onCall(
  {
    memory: "512MiB",
    timeoutSeconds: 120,
  },
  async (request) => {
    const uid = request.auth?.uid;
    
    if (!uid) {
      throw new HttpsError("unauthenticated", "Must be logged in");
    }

    try {
      // Gather user's learning data
      const [progressSnap, sessionsSnap, userDoc] = await Promise.all([
        db.collection(`users/${uid}/learning_progress`).get(),
        db.collection(`users/${uid}/game_sessions`)
          .orderBy('completedAt', 'desc')
          .limit(50)
          .get(),
        db.doc(`users/${uid}`).get(),
      ]);

      const userData = userDoc.data() || {};
      const grade = userData.grade;
      const preferredLevel = userData.preferredLevel;

      // Compile progress data
      const exercises = progressSnap.docs.map(doc => ({
        id: doc.id,
        ...doc.data(),
      }));

      const gameSessions = sessionsSnap.docs.map(doc => doc.data());

      // Calculate insights
      const completedExercises = exercises.filter(e => e.isCompleted).length;
      const averageAccuracy = gameSessions.length > 0
        ? gameSessions.reduce((sum, s) => sum + (s.accuracy || 0), 0) / gameSessions.length
        : 0;

      const insights = {
        generatedAt: new Date(),
        summary: {
          totalExercises: exercises.length,
          completedExercises,
          completionRate: exercises.length > 0 
            ? Math.round((completedExercises / exercises.length) * 100) 
            : 0,
          gamesPlayed: gameSessions.length,
          averageAccuracy: Math.round(averageAccuracy * 100) / 100,
        },
        recommendations: [],
        achievements: [],
      };

      // Generate recommendations based on progress
      if (completedExercises === 0) {
        insights.recommendations.push({
          type: 'start',
          message: 'Start with Tone Recognition to learn the basics!',
          route: '/learn/elementary/tone_recognition',
        });
      } else if (averageAccuracy < 70) {
        insights.recommendations.push({
          type: 'practice',
          message: 'Practice more with easier games to build your skills.',
          route: '/learn/games',
        });
      } else if (averageAccuracy > 90) {
        insights.recommendations.push({
          type: 'challenge',
          message: 'You\'re doing great! Try the advanced challenges.',
          route: '/learn/intermediate',
        });
      }

      // Check for achievements
      if (gameSessions.length >= 10) {
        insights.achievements.push({
          id: 'games_10',
          name: 'Game Explorer',
          description: 'Played 10 games',
        });
      }
      if (averageAccuracy >= 95 && gameSessions.length >= 5) {
        insights.achievements.push({
          id: 'accuracy_master',
          name: 'Accuracy Master',
          description: 'Maintained 95%+ accuracy across 5+ games',
        });
      }

      // Save insights to Firestore
      await db.doc(`users/${uid}/insights/latest`).set(insights);

      return insights;
    } catch (error) {
      logger.error("Generate insights error:", error);
      throw new HttpsError("internal", "Failed to generate insights");
    }
  }
);

/**
 * Weekly Learning Report (Scheduled)
 * Generates and optionally emails weekly progress reports
 */
exports.weeklyLearningReport = onSchedule(
  {
    schedule: "every sunday 09:00",
    timeZone: "Europe/Berlin",
    memory: "512MiB",
  },
  async (event) => {
    logger.info("Starting weekly learning report generation...");

    try {
      // Get all active users (active in last 7 days)
      const weekAgo = new Date();
      weekAgo.setDate(weekAgo.getDate() - 7);

      const activeUsersSnap = await db
        .collection("users")
        .where("lastActiveAt", ">", weekAgo)
        .get();

      logger.info(`Generating reports for ${activeUsersSnap.size} active users`);

      let processed = 0;
      for (const userDoc of activeUsersSnap.docs) {
        try {
          const uid = userDoc.id;
          const userData = userDoc.data();

          // Get this week's game sessions
          const sessionsSnap = await db
            .collection(`users/${uid}/game_sessions`)
            .where('completedAt', '>', weekAgo)
            .get();

          // Get learning progress updates
          const progressSnap = await db
            .collection(`users/${uid}/learning_progress`)
            .where('lastAttemptAt', '>', weekAgo)
            .get();

          const report = {
            weekEnding: new Date(),
            gamesThisWeek: sessionsSnap.size,
            exercisesThisWeek: progressSnap.size,
            totalScore: sessionsSnap.docs.reduce((sum, doc) => sum + (doc.data().score || 0), 0),
            // Add more stats as needed
          };

          // Save report
          await db.collection(`users/${uid}/weekly_reports`).add(report);

          // TODO: If user has email notifications enabled, send email via SendGrid/Mailgun
          // This requires setting up an email service with Blaze plan

          processed++;
        } catch (error) {
          logger.error(`Error processing user ${userDoc.id}:`, error);
        }
      }

      logger.info(`Weekly reports complete. Processed: ${processed}`);
      return { processed };
    } catch (error) {
      logger.error("Weekly report job failed:", error);
      throw error;
    }
  }
);

/**
 * Leaderboard Update (Scheduled)
 * Aggregates game scores into global and grade-level leaderboards
 */
exports.updateLeaderboards = onSchedule(
  {
    schedule: "every 6 hours",
    timeZone: "UTC",
    memory: "512MiB",
  },
  async (event) => {
    logger.info("Starting leaderboard update...");

    try {
      // Get all users with game progress
      const usersSnap = await db.collection("users").get();

      const leaderboardData = {
        global: [],
        byGrade: {},
      };

      for (const userDoc of usersSnap.docs) {
        const userData = userDoc.data();
        const uid = userDoc.id;

        // Get user's overall game progress
        const progressDoc = await db.doc(`users/${uid}/game_progress/overall`).get();
        if (!progressDoc.exists) continue;

        const progress = progressDoc.data();
        const totalScore = Object.values(progress.statsPerGame || {})
          .reduce((sum, stats) => sum + (stats.totalScore || 0), 0);

        if (totalScore === 0) continue;

        const entry = {
          odUserId: uid,
          displayName: userData.firstName || userData.username || 'Anonymous',
          totalScore,
          grade: userData.grade || null,
          lastPlayedAt: progress.lastPlayedAt,
        };

        leaderboardData.global.push(entry);

        // Add to grade-specific leaderboard
        if (userData.grade) {
          if (!leaderboardData.byGrade[userData.grade]) {
            leaderboardData.byGrade[userData.grade] = [];
          }
          leaderboardData.byGrade[userData.grade].push(entry);
        }
      }

      // Sort and trim leaderboards
      leaderboardData.global.sort((a, b) => b.totalScore - a.totalScore);
      leaderboardData.global = leaderboardData.global.slice(0, 100);

      for (const grade of Object.keys(leaderboardData.byGrade)) {
        leaderboardData.byGrade[grade].sort((a, b) => b.totalScore - a.totalScore);
        leaderboardData.byGrade[grade] = leaderboardData.byGrade[grade].slice(0, 50);
      }

      // Save leaderboards
      await db.doc("leaderboards/global").set({
        updatedAt: new Date(),
        entries: leaderboardData.global,
      });

      for (const [grade, entries] of Object.entries(leaderboardData.byGrade)) {
        await db.doc(`leaderboards/grade_${grade}`).set({
          updatedAt: new Date(),
          grade: parseInt(grade),
          entries,
        });
      }

      logger.info(`Leaderboards updated. Global: ${leaderboardData.global.length} entries`);
      return { success: true };
    } catch (error) {
      logger.error("Leaderboard update failed:", error);
      throw error;
    }
  }
);

/**
 * Send Push Notification
 * Callable function to send push notifications (requires FCM setup)
 */
exports.sendNotification = onCall(
  {
    memory: "256MiB",
  },
  async (request) => {
    // This is an admin-only function for now
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError("unauthenticated", "Must be logged in");
    }

    // Check if user is admin (you'll need to set up admin users)
    const userDoc = await db.doc(`users/${uid}`).get();
    if (userDoc.data()?.role !== 'admin') {
      throw new HttpsError("permission-denied", "Admin only");
    }

    const { targetUid, title, body, data } = request.data;

    // Get target user's FCM token
    const targetUser = await db.doc(`users/${targetUid}`).get();
    const fcmToken = targetUser.data()?.fcmToken;

    if (!fcmToken) {
      throw new HttpsError("not-found", "User has no FCM token");
    }

    // TODO: Send via Firebase Cloud Messaging
    // const message = {
    //   notification: { title, body },
    //   data: data || {},
    //   token: fcmToken,
    // };
    // await getMessaging().send(message);

    logger.info(`Notification sent to ${targetUid}`);
    return { success: true };
  }
);

/**
 * Export User Data (GDPR compliance)
 * Exports all user data for data portability
 */
exports.exportUserData = onCall(
  {
    memory: "512MiB",
    timeoutSeconds: 120,
  },
  async (request) => {
    const uid = request.auth?.uid;
    
    if (!uid) {
      throw new HttpsError("unauthenticated", "Must be logged in");
    }

    try {
      const exportData = {
        exportedAt: new Date().toISOString(),
        userId: uid,
        profile: null,
        recordings: [],
        gameSessions: [],
        gameProgress: null,
        learningProgress: [],
        settings: [],
      };

      // Get profile
      const profileDoc = await db.doc(`users/${uid}`).get();
      if (profileDoc.exists) {
        const data = { ...profileDoc.data() };
        // Remove sensitive internal fields
        delete data.fcmToken;
        exportData.profile = data;
      }

      // Get all subcollections
      const collections = ['recordings', 'game_sessions', 'learning_progress', 'settings'];
      
      for (const collection of collections) {
        const snap = await db.collection(`users/${uid}/${collection}`).get();
        exportData[collection.replace('_', '')] = snap.docs.map(doc => ({
          id: doc.id,
          ...doc.data(),
        }));
      }

      // Get game progress
      const progressDoc = await db.doc(`users/${uid}/game_progress/overall`).get();
      if (progressDoc.exists) {
        exportData.gameProgress = progressDoc.data();
      }

      logger.info(`Exported data for user ${uid}`);
      return exportData;
    } catch (error) {
      logger.error("Export user data error:", error);
      throw new HttpsError("internal", "Failed to export data");
    }
  }
);

// ============================================================================
// EDUCATION FEATURES - CLASSES, STUDENTS, ASSIGNMENTS
// ============================================================================

// Configuration for education features
const PSEUDO_EMAIL_DOMAIN = "studentemail.steamflow.hu";
const CLASS_CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const CLASS_CODE_LENGTH = 6;

/**
 * Generate a random class code
 */
function generateClassCode() {
  let code = "";
  for (let i = 0; i < CLASS_CODE_LENGTH; i++) {
    code += CLASS_CODE_CHARS.charAt(Math.floor(Math.random() * CLASS_CODE_CHARS.length));
  }
  return code;
}

/**
 * Generate pseudo-email for teacher-created student accounts
 */
function generatePseudoEmail(username) {
  return `${username.toLowerCase()}@${PSEUDO_EMAIL_DOMAIN}`;
}

/**
 * Generate a random temporary password
 */
function generateTempPassword(length = 8) {
  const chars = "abcdefghjkmnpqrstuvwxyz23456789";
  let password = "";
  for (let i = 0; i < length; i++) {
    password += chars.charAt(Math.floor(Math.random() * chars.length));
  }
  return password;
}

/**
 * Invite Student By Email
 * Creates an invitation record for a student to join a class
 */
exports.inviteStudentByEmail = onCall(
  {
    memory: "256MiB",
  },
  async (request) => {
    const teacherUid = request.auth?.uid;
    
    if (!teacherUid) {
      throw new HttpsError("unauthenticated", "Must be logged in");
    }

    const { classId, email, expiresInDays = 7 } = request.data;

    if (!classId || !email) {
      throw new HttpsError("invalid-argument", "classId and email are required");
    }

    const normalizedEmail = email.trim().toLowerCase();

    try {
      // Verify teacher owns this class
      const classDoc = await db.doc(`classes/${classId}`).get();
      if (!classDoc.exists) {
        throw new HttpsError("not-found", "Class not found");
      }
      
      const classData = classDoc.data();
      if (classData.teacherId !== teacherUid) {
        throw new HttpsError("permission-denied", "You don't own this class");
      }

      // Check for existing pending invite
      const existingInvites = await db.collection("classInvites")
        .where("classId", "==", classId)
        .where("email", "==", normalizedEmail)
        .where("status", "==", "pending")
        .get();

      if (!existingInvites.empty) {
        throw new HttpsError("already-exists", "An invitation is already pending for this email");
      }

      // Create invite
      const expiresAt = new Date();
      expiresAt.setDate(expiresAt.getDate() + expiresInDays);

      const inviteRef = await db.collection("classInvites").add({
        classId,
        className: classData.name,
        email: normalizedEmail,
        status: "pending",
        createdBy: teacherUid,
        expiresAt,
        createdAt: new Date(),
      });

      // Check if user with this email already exists
      let existingUserUid = null;
      try {
        const emailHash = hashEmail(normalizedEmail);
        const emailDoc = await db.doc(`emails/${emailHash}`).get();
        if (emailDoc.exists) {
          existingUserUid = emailDoc.data().ownerUid;
          
          // Create a notification marker for the existing user
          await db.doc(`users/${existingUserUid}`).update({
            pendingClassInvites: FieldValue.increment(1),
          });
        }
      } catch (e) {
        // User doesn't exist, that's fine
      }

      logger.info(`Created invite ${inviteRef.id} for ${normalizedEmail} to class ${classId}`);

      return {
        success: true,
        inviteId: inviteRef.id,
        existingUser: existingUserUid !== null,
        message: existingUserUid 
          ? "Invitation sent. User will see it in their app."
          : "Invitation created. User will claim it when they sign up.",
      };
    } catch (error) {
      if (error instanceof HttpsError) throw error;
      logger.error("Invite student error:", error);
      throw new HttpsError("internal", "Failed to send invitation");
    }
  }
);

/**
 * Claim Invite
 * Claims a pending class invitation
 */
exports.claimInvite = onCall(
  {
    memory: "256MiB",
  },
  async (request) => {
    const uid = request.auth?.uid;
    
    if (!uid) {
      throw new HttpsError("unauthenticated", "Must be logged in");
    }

    const { inviteId } = request.data;

    if (!inviteId) {
      throw new HttpsError("invalid-argument", "inviteId is required");
    }

    try {
      // Get invite
      const inviteDoc = await db.doc(`classInvites/${inviteId}`).get();
      if (!inviteDoc.exists) {
        throw new HttpsError("not-found", "Invitation not found");
      }

      const invite = inviteDoc.data();

      // Verify invite is still valid
      if (invite.status !== "pending") {
        throw new HttpsError("failed-precondition", "Invitation is no longer valid");
      }

      if (invite.expiresAt && invite.expiresAt.toDate() < new Date()) {
        // Mark as expired
        await db.doc(`classInvites/${inviteId}`).update({ status: "expired" });
        throw new HttpsError("failed-precondition", "Invitation has expired");
      }

      // Verify user's email matches invite (optional - for security)
      const userDoc = await db.doc(`users/${uid}`).get();
      const userData = userDoc.data() || {};
      const userEmail = userData.email?.toLowerCase();

      if (userEmail && userEmail !== invite.email) {
        throw new HttpsError("permission-denied", "Email doesn't match invitation");
      }

      // Get class data
      const classDoc = await db.doc(`classes/${invite.classId}`).get();
      if (!classDoc.exists) {
        throw new HttpsError("not-found", "Class no longer exists");
      }
      const classData = classDoc.data();

      // Check if already a member
      const existingMember = await db.doc(`classes/${invite.classId}/members/${uid}`).get();
      if (existingMember.exists && existingMember.data().status === "active") {
        throw new HttpsError("already-exists", "You are already a member of this class");
      }

      // Add membership
      const batch = db.batch();

      batch.set(db.doc(`classes/${invite.classId}/members/${uid}`), {
        roleInClass: "student",
        status: "active",
        joinedAt: new Date(),
        inviteId,
      });

      batch.set(db.doc(`users/${uid}/enrollments/${invite.classId}`), {
        teacherId: classData.teacherId,
        roleInClass: "student",
        status: "active",
        joinedAt: new Date(),
        classNameSnapshot: classData.name,
        gradeSnapshot: classData.grade || null,
        subjectSnapshot: classData.subject || null,
      });

      // Update invite status
      batch.update(db.doc(`classInvites/${inviteId}`), {
        status: "claimed",
        claimedAt: new Date(),
        claimedBy: uid,
      });

      // Update class student count
      batch.update(db.doc(`classes/${invite.classId}`), {
        studentCount: FieldValue.increment(1),
      });

      // Clear notification marker if exists
      if (userData.pendingClassInvites > 0) {
        batch.update(db.doc(`users/${uid}`), {
          pendingClassInvites: FieldValue.increment(-1),
        });
      }

      await batch.commit();

      logger.info(`User ${uid} claimed invite ${inviteId} for class ${invite.classId}`);

      return {
        success: true,
        classId: invite.classId,
        className: invite.className,
        message: "Successfully joined the class!",
      };
    } catch (error) {
      if (error instanceof HttpsError) throw error;
      logger.error("Claim invite error:", error);
      throw new HttpsError("internal", "Failed to claim invitation");
    }
  }
);

/**
 * Validate Class Code
 * Validates a class code and returns class info (without joining)
 */
exports.validateClassCode = onCall(
  {
    memory: "256MiB",
  },
  async (request) => {
    const { code } = request.data;

    if (!code) {
      throw new HttpsError("invalid-argument", "code is required");
    }

    const normalizedCode = code.toUpperCase().trim();

    try {
      // Look up code
      const codeDoc = await db.doc(`classCodes/${normalizedCode}`).get();
      if (!codeDoc.exists) {
        return { valid: false, message: "Invalid class code" };
      }

      const codeData = codeDoc.data();
      const classId = codeData.classId;

      // Get class info
      const classDoc = await db.doc(`classes/${classId}`).get();
      if (!classDoc.exists) {
        return { valid: false, message: "Class no longer exists" };
      }

      const classData = classDoc.data();

      // Check if code is active
      if (!classData.classCodeActive) {
        return { valid: false, message: "Class code is currently disabled" };
      }

      // Check if class is archived
      if (classData.archived) {
        return { valid: false, message: "Class is archived" };
      }

      // Get teacher name
      const teacherDoc = await db.doc(`users/${classData.teacherId}`).get();
      const teacherName = teacherDoc.exists 
        ? teacherDoc.data().displayName 
        : "Unknown Teacher";

      return {
        valid: true,
        classId,
        className: classData.name,
        teacherName,
        grade: classData.grade,
        subject: classData.subject,
        requiresApproval: classData.requiresApproval || false,
        studentCount: classData.studentCount || 0,
      };
    } catch (error) {
      logger.error("Validate class code error:", error);
      throw new HttpsError("internal", "Failed to validate code");
    }
  }
);

/**
 * Rotate Class Code
 * Generates a new class code and invalidates the old one
 */
exports.rotateClassCode = onCall(
  {
    memory: "256MiB",
  },
  async (request) => {
    const teacherUid = request.auth?.uid;
    
    if (!teacherUid) {
      throw new HttpsError("unauthenticated", "Must be logged in");
    }

    const { classId } = request.data;

    if (!classId) {
      throw new HttpsError("invalid-argument", "classId is required");
    }

    try {
      // Verify teacher owns this class
      const classDoc = await db.doc(`classes/${classId}`).get();
      if (!classDoc.exists) {
        throw new HttpsError("not-found", "Class not found");
      }
      
      const classData = classDoc.data();
      if (classData.teacherId !== teacherUid) {
        throw new HttpsError("permission-denied", "You don't own this class");
      }

      const oldCode = classData.classCode;

      // Generate new unique code
      let newCode;
      let attempts = 0;
      do {
        newCode = generateClassCode();
        const existing = await db.doc(`classCodes/${newCode}`).get();
        if (!existing.exists) break;
        attempts++;
      } while (attempts < 10);

      if (attempts >= 10) {
        throw new HttpsError("internal", "Failed to generate unique code");
      }

      // Atomic update
      const batch = db.batch();

      // Delete old code
      if (oldCode) {
        batch.delete(db.doc(`classCodes/${oldCode}`));
      }

      // Create new code
      batch.set(db.doc(`classCodes/${newCode}`), {
        classId,
        teacherId: teacherUid,
        createdAt: new Date(),
      });

      // Update class
      batch.update(db.doc(`classes/${classId}`), {
        classCode: newCode,
        updatedAt: new Date(),
      });

      await batch.commit();

      logger.info(`Rotated class code for ${classId}: ${oldCode} -> ${newCode}`);

      return {
        success: true,
        newCode,
        message: "Class code rotated successfully",
      };
    } catch (error) {
      if (error instanceof HttpsError) throw error;
      logger.error("Rotate class code error:", error);
      throw new HttpsError("internal", "Failed to rotate class code");
    }
  }
);

/**
 * Reset Student Password
 * Allows teacher to reset a student's password (for username accounts only)
 */
exports.resetStudentPassword = onCall(
  {
    memory: "256MiB",
  },
  async (request) => {
    const teacherUid = request.auth?.uid;
    
    if (!teacherUid) {
      throw new HttpsError("unauthenticated", "Must be logged in");
    }

    const { classId, studentUid, newPassword } = request.data;

    if (!classId || !studentUid) {
      throw new HttpsError("invalid-argument", "classId and studentUid are required");
    }

    try {
      // Verify teacher owns this class
      const classDoc = await db.doc(`classes/${classId}`).get();
      if (!classDoc.exists) {
        throw new HttpsError("not-found", "Class not found");
      }
      
      const classData = classDoc.data();
      if (classData.teacherId !== teacherUid) {
        throw new HttpsError("permission-denied", "You don't own this class");
      }

      // Verify student is in this class
      const memberDoc = await db.doc(`classes/${classId}/members/${studentUid}`).get();
      if (!memberDoc.exists || memberDoc.data().status !== "active") {
        throw new HttpsError("not-found", "Student not found in this class");
      }

      // Get student data
      const studentDoc = await db.doc(`users/${studentUid}`).get();
      if (!studentDoc.exists) {
        throw new HttpsError("not-found", "Student account not found");
      }

      const studentData = studentDoc.data();

      // Only allow reset for teacher-created accounts (pseudo-email)
      if (!studentData.internalLoginEmail || 
          !studentData.internalLoginEmail.endsWith(`@${PSEUDO_EMAIL_DOMAIN}`)) {
        throw new HttpsError(
          "failed-precondition", 
          "Can only reset password for teacher-created accounts"
        );
      }

      // Verify this teacher created the account
      if (studentData.createdByTeacherId !== teacherUid) {
        throw new HttpsError(
          "permission-denied",
          "You can only reset passwords for accounts you created"
        );
      }

      // Check if student has linked their own real email
      // If they have a real email that's different from the internal pseudo-email,
      // they can use the normal password reset flow
      const realEmail = studentData.email;
      if (realEmail && 
          realEmail !== studentData.internalLoginEmail &&
          !realEmail.endsWith(`@${PSEUDO_EMAIL_DOMAIN}`)) {
        throw new HttpsError(
          "failed-precondition", 
          "Student has linked their own email. They can reset password using email."
        );
      }

      // Generate or use provided password
      const tempPassword = newPassword || generateTempPassword();

      // Update Firebase Auth password
      await auth.updateUser(studentUid, {
        password: tempPassword,
      });

      logger.info(`Reset password for student ${studentUid} in class ${classId}`);

      return {
        success: true,
        temporaryPassword: tempPassword,
        message: "Password reset successfully",
      };
    } catch (error) {
      if (error instanceof HttpsError) throw error;
      logger.error("Reset student password error:", error);
      throw new HttpsError("internal", "Failed to reset password");
    }
  }
);

/**
 * Delete Unactivated Student Account
 * Allows teacher to delete a student account they created that hasn't been activated yet
 */
exports.deleteUnactivatedStudentAccount = onCall(
  {
    memory: "256MiB",
  },
  async (request) => {
    const teacherUid = request.auth?.uid;
    
    if (!teacherUid) {
      throw new HttpsError("unauthenticated", "Must be logged in");
    }

    const { classId, accountId, studentUid, username } = request.data;

    if (!classId || !accountId || !studentUid) {
      throw new HttpsError("invalid-argument", "classId, accountId, and studentUid are required");
    }

    try {
      // Verify teacher owns this class
      const classDoc = await db.doc(`classes/${classId}`).get();
      if (!classDoc.exists) {
        throw new HttpsError("not-found", "Class not found");
      }
      
      const classData = classDoc.data();
      if (classData.teacherId !== teacherUid) {
        throw new HttpsError("permission-denied", "You don't own this class");
      }

      // Get the created account record
      const accountDoc = await db.doc(`createdStudentAccounts/${accountId}`).get();
      if (!accountDoc.exists) {
        throw new HttpsError("not-found", "Account record not found");
      }

      const accountData = accountDoc.data();
      
      // Verify the teacher created this account and it's for this class
      if (accountData.createdBy !== teacherUid) {
        throw new HttpsError("permission-denied", "You didn't create this account");
      }
      if (accountData.classId !== classId) {
        throw new HttpsError("permission-denied", "Account doesn't belong to this class");
      }

      // Check if account has been activated
      if (accountData.status === 'activated' || accountData.activated === true) {
        throw new HttpsError(
          "failed-precondition", 
          "Cannot delete activated account. Remove student from class instead."
        );
      }

      // Start batch delete
      const batch = db.batch();

      // 1. Delete the createdStudentAccounts record
      batch.delete(db.doc(`createdStudentAccounts/${accountId}`));

      // 2. Delete username reservation if exists
      if (username) {
        const normalizedUsername = username.toLowerCase();
        batch.delete(db.doc(`usernames/${normalizedUsername}`));
      }

      // 3. Delete user document if exists (and its subcollections)
      const userDoc = await db.doc(`users/${studentUid}`).get();
      if (userDoc.exists) {
        // Delete subcollections first
        const subcollections = ["recordings", "game_sessions", "game_progress", "settings", "learning_progress", "ai_data", "sound_presets", "enrollments"];
        for (const subcollection of subcollections) {
          const snapshot = await db.collection(`users/${studentUid}/${subcollection}`).get();
          snapshot.docs.forEach((doc) => batch.delete(doc.ref));
        }
        batch.delete(db.doc(`users/${studentUid}`));
      }

      // 4. Delete class membership if exists
      batch.delete(db.doc(`classes/${classId}/members/${studentUid}`));

      // Commit batch
      await batch.commit();

      // 5. Delete Firebase Auth user (must be done separately, not in batch)
      try {
        await auth.deleteUser(studentUid);
        logger.info(`Deleted Firebase Auth user ${studentUid}`);
      } catch (authError) {
        // User might not exist in Auth if creation partially failed
        if (authError.code !== 'auth/user-not-found') {
          logger.warn(`Failed to delete Auth user ${studentUid}:`, authError);
        }
      }

      logger.info(`Successfully deleted unactivated student account ${studentUid} from class ${classId}`);

      return {
        success: true,
        message: "Account deleted successfully",
      };
    } catch (error) {
      if (error instanceof HttpsError) throw error;
      logger.error("Delete unactivated student account error:", error);
      throw new HttpsError("internal", "Failed to delete account");
    }
  }
);

/**
 * Get Pending Invites for User
 * Returns all pending class invitations for a user's email
 */
exports.getPendingInvites = onCall(
  {
    memory: "256MiB",
  },
  async (request) => {
    const uid = request.auth?.uid;
    
    if (!uid) {
      throw new HttpsError("unauthenticated", "Must be logged in");
    }

    try {
      // Get user's email
      const userDoc = await db.doc(`users/${uid}`).get();
      if (!userDoc.exists) {
        return { invites: [] };
      }

      const email = userDoc.data().email?.toLowerCase();
      if (!email) {
        return { invites: [] };
      }

      // Get pending invites
      const now = new Date();
      const invitesSnap = await db.collection("classInvites")
        .where("email", "==", email)
        .where("status", "==", "pending")
        .get();

      const invites = [];
      for (const doc of invitesSnap.docs) {
        const invite = doc.data();
        
        // Skip expired invites
        if (invite.expiresAt && invite.expiresAt.toDate() < now) {
          continue;
        }

        // Get teacher name
        const classDoc = await db.doc(`classes/${invite.classId}`).get();
        if (!classDoc.exists) continue;
        
        const classData = classDoc.data();
        const teacherDoc = await db.doc(`users/${classData.teacherId}`).get();
        const teacherName = teacherDoc.exists 
          ? teacherDoc.data().displayName 
          : "Unknown Teacher";

        invites.push({
          inviteId: doc.id,
          classId: invite.classId,
          className: invite.className,
          teacherName,
          createdAt: invite.createdAt.toDate().toISOString(),
          expiresAt: invite.expiresAt?.toDate().toISOString() || null,
        });
      }

      return { invites };
    } catch (error) {
      logger.error("Get pending invites error:", error);
      throw new HttpsError("internal", "Failed to get invites");
    }
  }
);

/**
 * Create a student account on behalf of a teacher
 * This uses Firebase Admin SDK to create the account without affecting the teacher's session
 */
exports.createStudentAccount = onCall(
  {
    memory: "256MiB",
  },
  async (request) => {
    const teacherId = request.auth?.uid;
    
    if (!teacherId) {
      throw new HttpsError("unauthenticated", "Must be logged in as a teacher");
    }

    const { username, firstName, lastName, classId, temporaryPassword } = request.data;

    // Validate required fields
    if (!username || !firstName || !lastName || !classId) {
      throw new HttpsError("invalid-argument", "Missing required fields");
    }

    const normalizedUsername = username.toLowerCase().trim();
    const displayName = `${firstName} ${lastName}`.trim();
    const pseudoEmail = `${normalizedUsername}@studentemail.steamflow.hu`;
    const password = temporaryPassword || generateTempPassword(8);

    logger.info(`Teacher ${teacherId} creating student account: ${normalizedUsername}`);

    try {
      // Verify teacher is the owner of the class
      const classDoc = await db.doc(`classes/${classId}`).get();
      if (!classDoc.exists) {
        throw new HttpsError("not-found", "Class not found");
      }
      
      const classData = classDoc.data();
      if (classData.teacherId !== teacherId) {
        throw new HttpsError("permission-denied", "Only the class teacher can create student accounts");
      }

      // Check if username is already taken
      const usernameDoc = await db.doc(`usernames/${normalizedUsername}`).get();
      if (usernameDoc.exists) {
        throw new HttpsError("already-exists", "Username already taken");
      }

      // Create Firebase Auth user
      const userRecord = await auth.createUser({
        email: pseudoEmail,
        password: password,
        displayName: displayName,
        emailVerified: true, // No verification needed for pseudo-email
      });

      const studentUid = userRecord.uid;
      logger.info(`Created Firebase Auth user: ${studentUid}`);

      // Use a batch to create all documents atomically
      const batch = db.batch();

      // Reserve username
      batch.set(db.doc(`usernames/${normalizedUsername}`), {
        ownerUid: studentUid,
        createdAt: FieldValue.serverTimestamp(),
        createdByTeacher: teacherId,
      });

      // Create user profile
      batch.set(db.doc(`users/${studentUid}`), {
        uid: studentUid,
        username: normalizedUsername,
        displayName: displayName,
        firstName: firstName,
        lastName: lastName,
        role: "student",
        internalLoginEmail: pseudoEmail,
        emailVerified: true,
        isAnonymous: false,
        authProviders: ["password"],
        needsPasswordChange: true,
        createdByTeacherId: teacherId,
        initialClassId: classId,
        studentProfile: {
          grade: null,
          parentEmail: null,
          notes: null,
        },
        createdAt: FieldValue.serverTimestamp(),
      });

      // Add membership to class (pending until activated)
      batch.set(
        db.doc(`classes/${classId}/members/${studentUid}`),
        {
          roleInClass: "student",
          status: "pending_activation",
          joinedAt: FieldValue.serverTimestamp(),
          addedBy: teacherId,
          studentHandle: displayName,
        }
      );

      // Add enrollment to user (pending until activated)
      batch.set(
        db.doc(`users/${studentUid}/enrollments/${classId}`),
        {
          classId: classId,
          teacherId: classData.teacherId,
          roleInClass: "student",
          status: "pending_activation",
          joinedAt: FieldValue.serverTimestamp(),
          classNameSnapshot: classData.name,
          gradeSnapshot: classData.grade || null,
          subjectSnapshot: classData.subject || null,
        }
      );

      // Create tracking record in createdStudentAccounts (for activation lookup and teacher view)
      batch.set(
        db.collection('createdStudentAccounts').doc(),
        {
          studentUid: studentUid,
          classId: classId,
          className: classData.name || '',
          username: normalizedUsername,
          displayName: displayName,
          temporaryPassword: password,
          status: 'pending',
          createdBy: teacherId,
          createdByTeacherId: teacherId,
          createdAt: FieldValue.serverTimestamp(),
        }
      );

      // Don't increment student count until activated
      // batch.update removed - will be done on activation

      await batch.commit();

      logger.info(`Successfully created student ${studentUid} in class ${classId}`);

      return {
        success: true,
        uid: studentUid,
        username: normalizedUsername,
        temporaryPassword: password,
        displayName: displayName,
        pseudoEmail: pseudoEmail,
      };
    } catch (error) {
      logger.error("Create student account error:", error);
      
      // If it's already an HttpsError, rethrow it
      if (error.code && error.code.startsWith("functions/")) {
        throw error;
      }
      
      throw new HttpsError("internal", error.message || "Failed to create student account");
    }
  }
);
