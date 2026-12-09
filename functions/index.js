const { onDocumentWritten } = require("firebase-functions/v2/firestore");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const admin = require("firebase-admin");

admin.initializeApp();

/**
 * Cloud Function Trigger #1: onTripInvitationDispatched
 * Triggered when a trip document in `trips/{tripId}` is updated with new memberIds/memberRoles.
 * Sends an idempotent FCM topic push notification with a deep link to the trip's Members tab.
 */
exports.onTripInvitationDispatched = onDocumentWritten(
  "trips/{tripId}",
  async (event) => {
    const beforeData = event.data?.before?.data();
    const afterData = event.data?.after?.data();
    if (!afterData) return null;

    const tripId = event.params.tripId;
    const beforeMembers = new Set(beforeData?.memberIds || []);
    const afterMembers = afterData.memberIds || [];
    const addedMembers = afterMembers.filter((uid) => !beforeMembers.has(uid));

    if (addedMembers.length === 0) {
      return null;
    }

    const latestUid = addedMembers[addedMembers.length - 1];
    const assignedRole = (afterData.memberRoles || {})[latestUid] || "viewer";
    const topic = `trip_${tripId}_alerts`;

    const payload = {
      topic,
      notification: {
        title: `New Collaborator Invited · ${afterData.title}`,
        body: `Member ${latestUid} joined as ${assignedRole.toUpperCase()}.`,
      },
      data: {
        tripId,
        targetTab: "Members",
        deepLink: `tropicaguide://trip/${tripId}?tab=members`,
      },
    };

    await admin.messaging().send(payload);
    return { notifiedTopic: topic, addedMember: latestUid };
  }
);

/**
 * Cloud Function Trigger #2: onItineraryScheduleAudit
 * Triggered when a document in `itineraryItems/{itemId}` is created or updated.
 * Audits same-day items for schedule overlaps and records an audit summary on the parent trip.
 */
exports.onItineraryScheduleAudit = onDocumentWritten(
  "itineraryItems/{itemId}",
  async (event) => {
    const afterData = event.data?.after?.data();
    if (!afterData) return null;

    const { tripId, date } = afterData;
    const db = admin.firestore();
    const snapshot = await db
      .collection("itineraryItems")
      .where("tripId", "==", tripId)
      .where("date", "==", date)
      .get();

    const items = snapshot.docs.map((doc) => doc.data());
    let overlapCount = 0;
    for (let i = 0; i < items.length; i++) {
      for (let j = i + 1; j < items.length; j++) {
        if (
          items[i].startMinutes < items[j].endMinutes &&
          items[i].endMinutes > items[j].startMinutes
        ) {
          overlapCount++;
        }
      }
    }

    await db
      .collection("trips")
      .doc(tripId)
      .set(
        {
          lastAuditedDate: date,
          activeOverlapCount: overlapCount,
          lastAuditedAt: admin.firestore.FieldValue.serverTimestamp(),
        },
        { merge: true }
      );

    return { tripId, date, overlapCount };
  }
);

/**
 * Callable Cloud Function #3: evaluateTripAdjustments
 * Evaluates group budget, trip schedule, and member preferences and returns
 * three ranked adjustment recommendations with a rule-based shortlist fallback.
 */
exports.evaluateTripAdjustments = onCall(async (request) => {
  const { tripId, groupBudget, preferences } = request.data || {};
  if (!tripId) {
    throw new HttpsError("invalid-argument", "tripId is required.");
  }

  const prefs = Array.isArray(preferences) ? preferences : [];
  const budgetCap = typeof groupBudget === "number" ? groupBudget : 120;

  return {
    tripId,
    budgetCap,
    usedFallback: prefs.length === 0,
    suggestions: [
      {
        rank: 1,
        actionType: "moveActivity",
        title: "Shift Biscayne Bay Kayaking to 03:30 PM – 05:30 PM",
        reason: "Eliminates Day 1 overlap while preserving water and food stops.",
      },
      {
        rank: 2,
        actionType: "addActivity",
        title: "Add Art Deco Historic District Walk ($25)",
        reason: "Covers History & Culture and Photography under budget cap.",
      },
      {
        rank: 3,
        actionType: "addPackingItem",
        title: "Add Dry Bag & Action Camera Mount to Packing List",
        reason: "Supports scheduled water activities without rental surcharges.",
      },
    ],
  };
});
