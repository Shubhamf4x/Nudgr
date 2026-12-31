const { before, after, beforeEach, describe, it } = require('node:test');

const {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} = require('@firebase/rules-unit-testing');
const fs = require('fs');
const path = require('path');

const RULES = fs.readFileSync(path.resolve(__dirname, '../firestore.rules'), 'utf8');
const avatarJpeg=fs.readFileSync(path.resolve(__dirname, '../test/avatar.jpg')).toString('base64');
const UID_A = 'uid-a-111111';
const UID_B = 'uid-b-222222';

let testEnv;

before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: 'demo-nudgr',
    firestore: { rules: RULES },
  });
});

after(async () => {
  await testEnv.cleanup();
});

beforeEach(async () => {
  await testEnv.clearFirestore();
});

function recentDb(uid, provider = 'google.com', age = 0) {
  return testEnv
    .authenticatedContext(uid, {
      auth_time: Math.floor(Date.now() / 1000) - age,
      firebase: { sign_in_provider: provider },
    })
    .firestore();
}

function authedDb(uid, provider = 'google.com') {
  return uid
    ? testEnv
        .authenticatedContext(uid, { email: uid === UID_A ? 'a@example.com' : 'b@example.com', firebase: { sign_in_provider: provider } })
        .firestore()
    : testEnv.unauthenticatedContext().firestore();
}

const noteData = (uid) => ({
  id: 'note-1',
  title: 'Test note',
  content: 'Hello world',
  categoryId: null,
  categoryName: null,
  tags: [],
  isPinned: false,
  isArchived: false,
  userId: uid,
  createdAt: '2026-01-01T00:00:00.000',
  updatedAt: '2026-01-01T00:00:00.000',
  isSynced: true,
});

const taskData = (uid) => ({
  id: 'task-1',
  title: 'Test task',
  description: null,
  categoryId: null,
  categoryName: null,
  priority: 'medium',
  dueDate: null,
  dueTime: null,
  isCompleted: false,
  isRecurring: false,
  recurrencePattern: null,
  tags: [],
  subtasks: [],
  reminderTime: null,
  userId: uid,
  createdAt: '2026-01-01T00:00:00.000',
  updatedAt: '2026-01-01T00:00:00.000',
  completedAt: null,
  isSynced: true,
});

const profileData = (uid, email) => ({
  id: uid,
  email,
  displayName: 'Test User',
  username: 'testuser',
  photoUrl: null,
  bio: null,
  isOnline: true,
  lastSeen: '2026-01-01T00:00:00.000',
  createdAt: '2026-01-01T00:00:00.000',
  updatedAt: '2026-01-01T00:00:00.000',
  preferences: {},
  statistics: { totalTasks: 0, completedTasks: 0, totalNotes: 0, focusMinutes: 0 },
});

describe('user profile docs users/{uid}', () => {
  it('owner can create own profile', async () => {
    await assertSucceeds(
      authedDb(UID_A).doc('users/uid-a-111111').set(profileData(UID_A, 'a@example.com'))
    );
  });

  it('owner can read own profile', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc('users/uid-a-111111').set(profileData(UID_A, 'a@example.com'));
    });
    await assertSucceeds(authedDb(UID_A).doc('users/uid-a-111111').get());
  });

  it("user B cannot read user A's profile", async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc('users/uid-a-111111').set(profileData(UID_A, 'a@example.com'));
    });
    await assertFails(authedDb(UID_B).doc('users/uid-a-111111').get());
  });

  it('unauthenticated cannot read profiles', async () => {
    await assertFails(authedDb(null).doc('users/uid-a-111111').get());
  });

  it('user cannot delete own profile doc without signing in again', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc('users/uid-a-111111').set(profileData(UID_A, 'a@example.com'));
    });
    await assertFails(authedDb(UID_A).doc('users/uid-a-111111').delete());
  });

  it('profile id field cannot be changed on update', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc('users/uid-a-111111').set(profileData(UID_A, 'a@example.com'));
    });
    await assertFails(
      authedDb(UID_A).doc('users/uid-a-111111').set({ id: UID_B }, { merge: true })
    );
  });

  it('createdAt is immutable on update', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc('users/uid-a-111111').set(profileData(UID_A, 'a@example.com'));
    });
    await assertFails(
      authedDb(UID_A)
        .doc('users/uid-a-111111')
        .set({ createdAt: '1999-01-01T00:00:00.000' }, { merge: true })
    );
  });
});

describe('notes users/{uid}/notes/{noteId}', () => {
  it('owner can create, read, update, delete own note', async () => {
    const db = authedDb(UID_A);
    const ref = db.doc('users/uid-a-111111/notes/note-1');
    await assertSucceeds(ref.set(noteData(UID_A)));
    await assertSucceeds(ref.get());
    await assertSucceeds(ref.set({ isPinned: true }, { merge: true }));
    await assertSucceeds(ref.delete());
  });

  it("user A cannot read user B's note", async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc('users/uid-b-222222/notes/note-1').set(noteData(UID_B));
    });
    await assertFails(authedDb(UID_A).doc('users/uid-b-222222/notes/note-1').get());
    await assertFails(
      authedDb(UID_A).doc('users/uid-b-222222/notes/note-1').set({ title: 'hacked' }, { merge: true })
    );
    await assertFails(authedDb(UID_A).doc('users/uid-b-222222/notes/note-1').delete());
  });

  it('cannot create a note inside another user subtree with own userId stamped', async () => {
    await assertFails(
      authedDb(UID_A).doc('users/uid-b-222222/notes/note-x').set(noteData(UID_A))
    );
  });

  it('unauthenticated cannot create notes', async () => {
    await assertFails(
      authedDb(null).doc('users/uid-a-111111/notes/note-1').set(noteData(UID_A))
    );
  });

  it('note with oversized title is rejected', async () => {
    const data = noteData(UID_A);
    data.title = 'x'.repeat(201);
    await assertFails(authedDb(UID_A).doc('users/uid-a-111111/notes/note-1').set(data));
  });
});

describe('tasks users/{uid}/tasks/{taskId}', () => {
  it('owner can create own task', async () => {
    await assertSucceeds(
      authedDb(UID_A).doc('users/uid-a-111111/tasks/task-1').set(taskData(UID_A))
    );
  });

  it("user A cannot modify user B's tasks", async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc('users/uid-b-222222/tasks/task-1').set(taskData(UID_B));
    });
    await assertFails(
      authedDb(UID_A).doc('users/uid-b-222222/tasks/task-1').set({ isCompleted: true }, { merge: true })
    );
  });

  it('task ownership field cannot be reassigned via update', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc('users/uid-a-111111/tasks/task-1').set(taskData(UID_A));
    });
    await assertFails(
      authedDb(UID_A)
        .doc('users/uid-a-111111/tasks/task-1')
        .set({ userId: UID_B }, { merge: true })
    );
  });

  it('invalid priority value is rejected', async () => {
    const data = taskData(UID_A);
    data.priority = 'other';
    await assertFails(authedDb(UID_A).doc('users/uid-a-111111/tasks/task-1').set(data));
  });

  it('every priority the app offers can sync', async () => {
    for (const priority of ['low', 'medium', 'high', 'urgent']) {
      await assertSucceeds(
        authedDb(UID_A).doc('users/uid-a-111111/tasks/task-1').set({ ...taskData(UID_A), priority })
      );
    }
  });
});

describe('steps users/{uid}/steps/{date}', () => {
  it('owner can write own step record', async () => {
    await assertSucceeds(
      authedDb(UID_A).doc('users/uid-a-111111/steps/2026-08-29').set({ date: '2026-08-29', stepCount: 1234 })
    );
  });

  it('date field must match document id', async () => {
    await assertFails(
      authedDb(UID_A).doc('users/uid-a-111111/steps/2026-08-29').set({ date: '2020-01-01', stepCount: 5 })
    );
  });

  it('step count cannot be negative', async () => {
    await assertFails(
      authedDb(UID_A).doc('users/uid-a-111111/steps/2026-08-29').set({ date: '2026-08-29', stepCount: -1 })
    );
  });

  it("user A cannot write into user B's steps", async () => {
    await assertFails(
      authedDb(UID_A).doc('users/uid-b-222222/steps/2026-08-29').set({ date: '2026-08-29', stepCount: 5 })
    );
  });
});

describe('focus sessions, categories', () => {
  it('owner can create focus session', async () => {
    const data = {
      id: 'fs-1',
      taskId: null,
      taskTitle: null,
      userId: UID_A,
      durationMinutes: 25,
      actualDurationMinutes: 25,
      sessionType: 'focus',
      sessionNumber: 1,
      isCompleted: true,
      startTime: '2026-01-01T00:00:00.000',
      endTime: '2026-01-01T00:25:00.000',
      createdAt: '2026-01-01T00:00:00.000',
      updatedAt: '2026-01-01T00:25:00.000',
      isSynced: true,
    };
    await assertSucceeds(authedDb(UID_A).doc('users/uid-a-111111/focus_sessions/fs-1').set(data));
  });

  it('focus session duration is capped', async () => {
    const data = {
      id: 'fs-1',
      userId: UID_A,
      durationMinutes: 2000,
      actualDurationMinutes: 0,
      startTime: '2026-01-01T00:00:00.000',
      createdAt: '2026-01-01T00:00:00.000',
    };
    await assertFails(authedDb(UID_A).doc('users/uid-a-111111/focus_sessions/fs-1').set(data));
  });

  it('owner can manage categories', async () => {
    const db = authedDb(UID_A);
    await assertSucceeds(
      db.doc('users/uid-a-111111/categories/cat-1').set({
        id: 'cat-1', name: 'Work', colorIndex: 1, icon: null, userId: UID_A,
        type: 'task', sortOrder: 0,
        createdAt: '2026-01-01T00:00:00.000', updatedAt: '2026-01-01T00:00:00.000', isSynced: true,
      })
    );
  });
});

describe('username mapping usernames/{username}', () => {
  it('legacy claim is private and its owner can remove the email', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc('usernames/alice').set({
        email: 'a@example.com', uid: UID_A, createdAt: '2026-01-01T00:00:00.000',
      });
    });
    for (const uid of [null, UID_B]) {
      await assertFails(authedDb(uid).doc('usernames/alice').get());
    }
    const own = authedDb(UID_A, 'password').doc('usernames/alice');
    await assertSucceeds(own.get());
    await assertSucceeds(own.set({uid: UID_A, createdAt: '2026-01-01T00:00:00.000'}));
    await assertFails(authedDb(UID_B).doc('usernames/alice').get());
    await assertFails(authedDb(UID_B).doc('usernames/alice').delete());
  });

  it('only signed-in users can check an unclaimed name', async () => {
    await assertFails(authedDb(null).doc('usernames/free').get());
    await assertSucceeds(authedDb(UID_A).doc('usernames/free').get());
  });

  it('rejects email fields even for the owner', async () => {
    await assertFails(authedDb(UID_A).doc('usernames/alice').set({
      uid: UID_A, email: 'a@example.com', createdAt: '2026-01-01T00:00:00.000',
    }));
  });

  it('denies username collection listing and mismatched claim emails', async () => {
    for (const uid of [null, UID_A]) {
      await assertFails(authedDb(uid).collection('usernames').limit(1).get());
    }
    await assertFails(authedDb(UID_A).doc('usernames/alice').set({
      uid: UID_A, email: 'b@example.com', createdAt: '2026-01-01T00:00:00.000',
    }));
  });

  it('authenticated user can claim a username mapped to own uid', async () => {
    await assertSucceeds(
      authedDb(UID_A).doc('usernames/alice').set({
        uid: UID_A, createdAt: '2026-01-01T00:00:00.000',
      })
    );
  });

  it('user cannot create a username mapping pointing at another uid', async () => {
    await assertFails(
      authedDb(UID_A).doc('usernames/bob').set({
        uid: UID_B, createdAt: '2026-01-01T00:00:00.000',
      })
    );
  });

  it('user cannot steal an existing username mapping via update', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc('usernames/alice').set({
        email: 'a@example.com', uid: UID_A, createdAt: '2026-01-01T00:00:00.000',
      });
    });
    await assertFails(
      authedDb(UID_B).doc('usernames/alice').set({ uid: UID_B }, { merge: true })
    );
  });

  it('invalid username doc id is rejected on create', async () => {
    await assertFails(
      authedDb(UID_A).doc('usernames/has space').set({
        uid: UID_A, createdAt: '2026-01-01T00:00:00.000',
      })
    );
  });
});

describe('cloud sync provider gating', () => {
  it('email accounts sync their own records and nobody else’s', async () => {
    const own = authedDb(UID_A, 'password');
    await assertSucceeds(own.doc('users/uid-a-111111/notes/note-1').set(noteData(UID_A)));
    await assertSucceeds(own.doc('users/uid-a-111111/notes/note-1').get());
    await assertSucceeds(own.doc('users/uid-a-111111/tasks/task-1').set(taskData(UID_A)));
    await assertFails(own.doc('users/uid-b-222222/notes/note-1').set(noteData(UID_B)));
    await assertFails(own.collection('users/uid-b-222222/notes').get());
  });

  it('other sign-in types cannot sync', async () => {
    for (const provider of ['anonymous', 'phone', 'custom']) {
      const db = authedDb(UID_A, provider);
      await assertFails(db.doc('users/uid-a-111111/notes/note-1').get());
      await assertFails(db.doc('users/uid-a-111111/notes/note-1').set(noteData(UID_A)));
    }
  });

  it('email/password users can still read and update their own profile doc', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc('users/uid-a-111111').set(profileData(UID_A, 'a@example.com'));
    });
    await assertSucceeds(authedDb(UID_A, 'password').doc('users/uid-a-111111').get());
    await assertSucceeds(
      authedDb(UID_A, 'password').doc('users/uid-a-111111').set({ bio: 'hello' }, { merge: true })
    );
  });

  it('google users keep full subcollection access', async () => {
    await assertSucceeds(
      authedDb(UID_A, 'google.com').doc('users/uid-a-111111/notes/note-1').set(noteData(UID_A))
    );
  });
});

describe('default deny', () => {
  it('unknown top-level collections are inaccessible', async () => {
    await assertFails(authedDb(UID_A).doc('anything/else').get());
    await assertFails(authedDb(UID_A).doc('anything/else').set({ x: 1 }));
  });

  it('unknown subcollections under users are inaccessible', async () => {
    await assertFails(authedDb(UID_A).doc('users/uid-a-111111/unknown/doc1').get());
    await assertFails(authedDb(UID_A).doc('users/uid-a-111111/unknown/doc1').set({ x: 1 }));
  });
});

describe('deletion markers', () => {
  it('writes the target ID separately from the marker document ID', async () => {
    const db=authedDb(UID_A);
    const ref=db.doc(`users/${UID_A}/tombstones/tasks~item`);
    const data={id:'item', type:'tasks',userId:UID_A,at:new Date().toISOString()};
    await assertSucceeds(ref.set(data));
    await assertFails(ref.set({...data,id:'tasks~item'}));
    await assertFails(authedDb(UID_B).doc(ref.path).get());
  });
});

describe('reinstall sync', () => {
  it('merges category edits without replacing the original creation date', async () => {
    const ref = authedDb(UID_A).doc('users/uid-a-111111/categories/work');
    const createdAt = '2026-01-01T00:00:00.000Z';
    await assertSucceeds(ref.set({id:'work', userId:UID_A, name:'Work', createdAt}));
    await assertFails(ref.set({createdAt:'2026-12-02T00:00:00.000Z'}, {merge:true}));
    await assertSucceeds(ref.set({name:'Projects', updatedAt:'2026-12-02T00:00:00.000Z'}, {merge:true}));
    if ((await ref.get()).data().createdAt !== createdAt) throw Error('Creation date changed');
  });

  it('restores and removes the cropped photo only on its owner profile', async () => {
    const path = 'users/uid-a-111111';
    const ref = authedDb(UID_A).doc(path);
    await assertSucceeds(ref.set(profileData(UID_A,'owner@example.com')));
    const customAvatar = {jpeg:avatarJpeg, revision:'2026-12-02T00:00:00Z'};
    await assertSucceeds(ref.set({customAvatar}, {merge:true}));
    const fresh = await assertSucceeds(authedDb(UID_A).doc(path).get());
    if (fresh.data().customAvatar.jpeg !== customAvatar.jpeg) throw Error('Photo missing');
    await assertFails(authedDb(UID_B).doc(path).get());
    await assertFails(authedDb(UID_B).doc(path).set({customAvatar}, {merge:true}));
    await assertSucceeds(ref.set({customAvatar:{jpeg:null, revision:'2026-12-03T00:00:00Z'}}, {merge:true}));
    if ((await ref.get()).data().customAvatar.jpeg !== null) throw Error('Photo not removed');
  });
});

it('keeps Play receipts and trial dates private even from the account owner', async () => {
  const path = 'users/' + UID_A + '/privateBilling/play';
  await testEnv.withSecurityRulesDisabled(ctx => ctx.firestore().doc(path).set({started: 1000}));
  for (const user of [UID_A, UID_B, null]) {
    const ref = authedDb(user).doc(path);
    await assertFails(ref.get());
    await assertFails(ref.set({started: 2000}));
    await assertFails(ref.delete());
  }
});

describe('Google Play trial', () => {
  const { serverTimestamp } = require('firebase/firestore');
  const path = 'users/' + UID_A + '/playTrial/access';
  const trial = () => ({startedAt: serverTimestamp(), customer: '1e2b24e9-66de-452d-a4af-2e20ed333d4a'});

  for (const provider of ['password','google.com']) {
    it('allows a single server timestamp for ' + provider, async () => {
      const ref = authedDb(UID_A, provider).doc(path);
      await assertSucceeds(ref.get());
      await assertSucceeds(ref.set(trial()));
      await assertSucceeds(ref.get());
      await assertFails(ref.set(trial()));
      await assertFails(ref.update({startedAt: serverTimestamp()}));
      await assertFails(ref.delete());
      await assertFails(ref.parent.get());
    });
  }

  it('rejects user-defined dates, IDs, paid flags and extra trial documents', async () => {
    const db = authedDb(UID_A);
    await assertFails(db.doc(path).set({...trial(), startedAt: new Date('2035-01-01')}));
    await assertFails(db.doc(path).set({...trial(), customer: 'email'}));
    await assertFails(db.doc(path).set({...trial(), paid: true}));
    await assertFails(db.doc(path + '2').set(trial()));
  });

  it('binds the confirmed trial to one immutable server timestamp per account',async()=>{
    const confirmed='users/'+UID_A+'/playTrial/confirmed';
    const ref=authedDb(UID_A,'password').doc(confirmed);
    const entry={startedAt:serverTimestamp()};
    await assertSucceeds(ref.get());
    await assertFails(ref.set({startedAt:new Date('2030-01-01')}));
    await assertFails(ref.set({...entry,paid:true}));
    await assertFails(authedDb(UID_B).doc(confirmed).set(entry));
    await assertSucceeds(ref.set(entry));
    await assertSucceeds(authedDb(UID_A).doc(confirmed).get());
    await assertFails(authedDb(UID_B).doc(confirmed).get());
    await assertFails(authedDb(null).doc(confirmed).get());
    await assertFails(ref.update(entry));
    await assertFails(ref.set(entry));
    await assertFails(ref.delete());
  });

  it('keeps customer identifiers private', async () => {
    for (const user of [UID_B, null]) {
      await assertFails(authedDb(user).doc(path).set(trial()));
    }
    await assertSucceeds(authedDb(UID_A).doc(path).set(trial()));
    for (const user of [UID_B, null]) {
      await assertFails(authedDb(user).doc(path).get());
      await assertFails(authedDb(user).doc(path).delete());
    }
  });
});

describe('private website request inbox', () => {
  const { serverTimestamp } = require('firebase/firestore');
  const path = 'privacyRequests/' + 'a'.repeat(32);
  const valid = () => ({type:'delete',email:'example+request@example.com',submitted:serverTimestamp()});
  it('accepts a request but prevents all client retrieval, replacement or removal', async () => {
    await assertSucceeds(authedDb(null).doc(path).set(valid()));
    for (const uid of [null,UID_A,UID_B]) {
      const ref = authedDb(uid).doc(path);
      await assertFails(ref.get());
      await assertFails(ref.parent.get());
      await assertFails(ref.set(valid()));
      await assertFails(ref.delete());
    }
  });
  it('refuses unrelated payloads, client timestamps and malformed addresses', async () => {
    const db = authedDb(null);
    for (const patch of [{type:'other'},{email:'invalid'},{email:'a'.repeat(260)+'@example.com'},{submitted:new Date(0)},{uid:UID_A}]) {
      await assertFails(db.doc(path).set({...valid(),...patch}));
    }
    await assertFails(db.doc('privacyRequests/random').set(valid()));
    await assertFails(db.doc(path + '/more/data').set(valid()));
  });
});

describe('current sync schema', () => {
  it('preserves legacy fields during profile changes', async () => {
    const ref = authedDb(UID_A).doc('users/' + UID_A);
    await testEnv.withSecurityRulesDisabled(ctx => ctx.firestore().doc(ref.path).set({
      ...profileData(UID_A, 'a@example.com'), legacy: true
    }));
    await assertSucceeds(ref.update({displayName:'Updated'}));
    await assertFails(ref.update({legacy:false}));
    await assertFails(ref.update({customAvatar:{jpeg:'invalid',revision:'2026-02-01'}}));
  });
  it('applies the task schema to edits as well as creation', async () => {
    const ref = authedDb(UID_A).doc('users/' + UID_A + '/tasks/task-1');
    await assertSucceeds(ref.set(taskData(UID_A)));
    await assertSucceeds(ref.update({isCompleted:true}));
    await assertSucceeds(ref.update({dueDate:'2026-02-04T09:30:00.123456Z'}));
    await assertFails(ref.update({dueDate:'invalid'}));
    await assertFails(ref.update({priority:'other'}));
    await assertFails(ref.update({extra:true}));
  });
});

describe('NutriTracker sync', () => {
  const base = 'users/' + UID_A;
  const food = () => ({
    id: 'food-1', day: '2026-12-01', name: 'Soup', meal: 'lunch',
    protein: 5, carbs: 12.5, fat: 2, labelCalories: null,
    updatedAt: '2026-12-01T09:00:00.000', userId: UID_A,
  });
  const targets = () => ({
    id: 'targets', energy: 2000, carbs: null, fat: 60, protein: null,
    updatedAt: '2026-12-01T09:00:00.000', userId: UID_A,
  });

  for (const provider of ['password', 'google.com']) {
    it('saves, reads and removes meals and targets for ' + provider, async () => {
      const db = authedDb(UID_A, provider);
      const { updatedAt, ...older } = food();
      await assertSucceeds(db.doc(base + '/food_entries/food-1').set(older));
      await assertSucceeds(db.doc(base + '/food_entries/food-1').set(food()));
      await assertSucceeds(db.collection(base + '/food_entries').get());
      await assertSucceeds(db.doc(base + '/food_entries/food-1').delete());
      await assertSucceeds(db.doc(base + '/tombstones/food_entries~food-1').set({
        id: 'food-1', type: 'food_entries', userId: UID_A, at: '2026-12-01T09:00:00.000Z',
      }));
      await assertSucceeds(db.collection(base + '/nutrition').get());
      await assertSucceeds(db.doc(base + '/nutrition/targets').set(targets()));
      await assertSucceeds(db.collection(base + '/nutrition').get());
    });
  }

  it('refuses invalid records and other accounts', async () => {
    const db = authedDb(UID_A);
    const entry = db.doc(base + '/food_entries/food-1');
    for (const change of [
      { name: '' }, { meal: 'brunch' }, { day: 'today' }, { protein: -1 },
      { fat: 'x' }, { carbs: null }, { extra: true }, { id: 'other' }, { userId: UID_B },
    ]) {
      await assertFails(entry.set({ ...food(), ...change }));
    }
    for (const change of [{ energy: -1 }, { fat: 'x' }, { extra: 1 }, { id: 'x' }]) {
      await assertFails(db.doc(base + '/nutrition/targets').set({ ...targets(), ...change }));
    }
    await assertFails(db.doc(base + '/nutrition/other').set({ ...targets(), id: 'other' }));
    await assertFails(authedDb(UID_B).doc(base + '/food_entries/food-1').set(food()));
    await assertFails(authedDb(UID_B).collection(base + '/food_entries').get());
    await assertFails(authedDb(null).collection(base + '/nutrition').get());
  });
});

describe('account erasure', () => {
  const base = 'users/' + UID_A;
  const paths = [
    '/tasks/x', '/notes/x', '/categories/x', '/focus_sessions/x', '/steps/2026-12-01',
    '/food_entries/x', '/nutrition/targets', '/tombstones/tasks~x',
    '/playTrial/access', '/playTrial/confirmed', '',
  ];
  beforeEach(() => testEnv.withSecurityRulesDisabled(async ctx => {
    for (const path of paths) await ctx.firestore().doc(base + path).set({ id: 'x' });
  }));

  it('a fresh login cannot independently reset trial history or replace a billing identity', async () => {
    const db = recentDb(UID_A);
    for (const name of ['access', 'confirmed']) {
      await assertFails(db.doc(base + '/playTrial/' + name).delete());
    }
    const batch = db.batch();
    for (const name of ['access', 'confirmed']) batch.delete(db.doc(base + '/playTrial/' + name));
    await assertFails(batch.commit());
  });

  for (const provider of ['password', 'google.com']) {
    it('a recent ' + provider + ' sign-in can remove everything it owns', async () => {
      const db = recentDb(UID_A, provider);
      for (const name of ['tasks','notes','categories','focus_sessions','steps','food_entries','nutrition','tombstones']) {
        await assertSucceeds(db.collection(base + '/' + name).get());
      }
      const batch = db.batch();
      for (const path of paths) batch.delete(db.doc(base + path));
      await assertSucceeds(batch.commit());
    });
  }

  it('old sign-ins, other accounts and visitors cannot erase', async () => {
    for (const db of [recentDb(UID_A, 'google.com', 900), recentDb(UID_B), authedDb(null)]) {
      for (const path of ['/tombstones/tasks~x', '/playTrial/access', '/playTrial/confirmed', '/nutrition/targets', '']) {
        await assertFails(db.doc(base + path).delete());
      }
    }
  });
});

describe('private trial ledger', () => {
  const { serverTimestamp } = require('firebase/firestore');
  const key = require('node:crypto').createHash('sha256').update('nudgr:trial:v1:' + UID_A).digest('hex');
  const history = 'trialHistory/' + key;
  const status = 'trialStatus/' + key;
  const confirmed = 'users/' + UID_A + '/playTrial/confirmed';
  it('accepts atomic confirmation and denies resets even after profile erasure', async () => {
    const db = recentDb(UID_A);
    await assertSucceeds(db.doc(history).get());
    await assertFails(db.doc(status).get());
    await assertFails(db.doc(history).set({startedAt:serverTimestamp()}));
    const batch = db.batch();
    for (const path of [history,confirmed]) batch.set(db.doc(path),{startedAt:serverTimestamp()});
    await assertSucceeds(batch.commit());
    await assertSucceeds(db.doc(status).get());
    await assertFails(db.doc(history).delete());
    await assertFails(db.doc(history).update({startedAt:serverTimestamp()}));
    await assertFails(authedDb(UID_B).doc(history).get());
    await assertFails(authedDb(UID_B).doc(status).get());
    await assertFails(db.collection('trialHistory').get());
    await assertSucceeds(db.doc(confirmed).delete());
    await assertFails(db.doc(confirmed).set({startedAt:serverTimestamp()}));
  });
  it('allows migration with the exact original timestamp and denies expired access', async () => {
    const db = authedDb(UID_A, 'password');
    const startedAt = new Date(Date.now()-7*86400000);
    await testEnv.withSecurityRulesDisabled(ctx => ctx.firestore().doc(confirmed).set({startedAt}));
    await assertFails(db.doc(history).set({startedAt:serverTimestamp()}));
    await assertFails(db.doc(history).set({startedAt, email:'extra'}));
    await assertSucceeds(db.doc(history).set({startedAt}));
    await assertFails(db.doc(status).get());
  });
});
