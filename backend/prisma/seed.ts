import sharp from 'sharp';
import { prisma } from '../src/config/prisma.js';
import { saveSecureImage } from '../src/utils/media.js';
import { generateReceiptNumber, hashPassword } from '../src/utils/password.js';

/**
 * Generates crisp stylized portrait SVG -> WebP images for seeded demo members
 * so the Owner Month-End Unpaid Face Radar looks realistic immediately!
 */
async function createStylizedFaceWebp(
  initials: string,
  accentHex: string,
  bgHex: string
): Promise<string> {
  const svg = `<svg width="512" height="512" viewBox="0 0 512 512" xmlns="http://www.w3.org/2000/svg">
    <defs>
      <radialGradient id="g" cx="50%" cy="35%" r="65%">
        <stop offset="0%" stop-color="${accentHex}" stop-opacity="0.45"/>
        <stop offset="100%" stop-color="${bgHex}" stop-opacity="1"/>
      </radialGradient>
    </defs>
    <rect width="512" height="512" fill="url(#g)"/>
    <circle cx="256" cy="186" r="78" fill="#1E2430" stroke="${accentHex}" stroke-width="6"/>
    <path d="M120 452 C120 344 180 296 256 296 C332 296 392 344 392 452" fill="#1E2430" stroke="${accentHex}" stroke-width="6"/>
    <text x="256" y="206" text-anchor="middle" fill="#FFFFFF" font-family="Arial, sans-serif" font-size="56" font-weight="bold">${initials}</text>
  </svg>`;
  const pngBuffer = await sharp(Buffer.from(svg)).png().toBuffer();
  return saveSecureImage(pngBuffer, 'faces');
}

async function main() {
  console.log('Seeding BODY LABS FITNESS NETWORK database...');

  const existingOwner = await prisma.user.findUnique({
    where: { username: 'isharabody@2021' },
  });
  if (existingOwner) {
    console.log('Seed data already exists (default owner IsharaBody@2021 found). Skipping.');
    return;
  }

  const now = new Date();
  const currentYear = now.getFullYear();
  const currentMonth = now.getMonth() + 1;
  const prevMonthDate = new Date(currentYear, currentMonth - 2, 1);
  const prevYear = prevMonthDate.getFullYear();
  const prevMonth = prevMonthDate.getMonth() + 1;
  const twoMonthsAgoDate = new Date(currentYear, currentMonth - 3, 1);
  const twoAgoYear = twoMonthsAgoDate.getFullYear();
  const twoAgoMonth = twoMonthsAgoDate.getMonth() + 1;

  // 1. Default Single Gym Owner Account (IsharaBody@2021 / 1234 — forced OTP-verified update on login)
  const owner = await prisma.user.create({
    data: {
      username: 'isharabody@2021',
      email: 'ishara@bodylabs.lk',
      fullName: 'Ishara (Body Labs Owner)',
      phone: '+94771002021',
      passwordHash: hashPassword('1234'),
      role: 'OWNER',
      phoneVerified: false,
      profileCompleted: false,
      mustChangePassword: true,
    },
  });

  // 2. Branches
  const colomboBranch = await prisma.branch.create({
    data: {
      ownerId: owner.id,
      name: 'Body Labs Colombo Flagship',
      code: 'CMB',
      address: '148 Galle Road, Colombo 03',
      phone: '+94 11 234 5678',
      defaultMonthlyFeeLkr: 7500,
      monthEndDueDay: 25,
    },
  });

  const kandyBranch = await prisma.branch.create({
    data: {
      ownerId: owner.id,
      name: 'Body Labs Kandy Arena',
      code: 'KND',
      address: '42 Peradeniya Road, Kandy',
      phone: '+94 81 223 4455',
      defaultMonthlyFeeLkr: 6000,
      monthEndDueDay: 28,
    },
  });

  // 3. Seed Demo Members (mix of Paid, Current-Month Unpaid, and 2-Month Overdue!)
  const demoMembers = [
    {
      username: 'kasun',
      password: 'Client@2026!',
      fullName: 'Kasun Jayawardena',
      phone: '+94 77 451 2231',
      cardNumber: 'BL-CMB-0001',
      branchId: colomboBranch.id,
      fee: 7500,
      initials: 'KJ',
      color: '#00E676',
      paidCurrent: true,
      paidPrev: true,
      paidTwoAgo: true,
      method: 'CASH',
    },
    {
      username: 'nimali',
      password: 'Client@2026!',
      fullName: 'Nimali Fernando',
      phone: '+94 71 882 3310',
      cardNumber: 'BL-CMB-0002',
      branchId: colomboBranch.id,
      fee: 7500,
      initials: 'NF',
      color: '#00D4FF',
      paidCurrent: true,
      paidPrev: true,
      paidTwoAgo: true,
      method: 'ONLINE_PAYHERE',
    },
    {
      username: 'dilshan',
      password: 'Client@2026!',
      fullName: 'Dilshan Bandara',
      phone: '+94 76 319 8842',
      cardNumber: 'BL-CMB-0003',
      branchId: colomboBranch.id,
      fee: 7500,
      initials: 'DB',
      color: '#FF2424',
      paidCurrent: false, // Unpaid this month!
      paidPrev: true,
      paidTwoAgo: true,
      method: 'CARD',
    },
    {
      username: 'tharindu',
      password: 'Client@2026!',
      fullName: 'Tharindu Silva',
      phone: '+94 77 908 1124',
      cardNumber: 'BL-CMB-0004',
      branchId: colomboBranch.id,
      fee: 7500,
      initials: 'TS',
      color: '#FFB300',
      paidCurrent: false, // 2 months overdue!
      paidPrev: false,
      paidTwoAgo: true,
      method: 'CASH',
    },
    {
      username: 'amaya',
      password: 'Client@2026!',
      fullName: 'Amaya Wickramasinghe',
      phone: '+94 70 654 7781',
      cardNumber: 'BL-KND-0001',
      branchId: kandyBranch.id,
      fee: 6000,
      initials: 'AW',
      color: '#FF2424',
      paidCurrent: false,
      paidPrev: true,
      paidTwoAgo: true,
      method: 'CASH',
    },
  ];

  for (const m of demoMembers) {
    const faceImageKey = await createStylizedFaceWebp(m.initials, m.color, '#0B0D12');
    const user = await prisma.user.create({
      data: {
        username: m.username,
        email: `${m.username}@bodylabs.lk`,
        fullName: m.fullName,
        phone: m.phone,
        passwordHash: hashPassword(m.password),
        role: 'CLIENT',
        mustChangePassword: m.username === 'dilshan',
        profileCompleted: m.username !== 'dilshan',
      },
    });

    const client = await prisma.clientProfile.create({
      data: {
        userId: user.id,
        branchId: m.branchId,
        cardNumber: m.cardNumber,
        fullName: m.fullName,
        phone: m.phone,
        monthlyFeeLkr: m.fee,
        faceImageKey,
        joinDate: twoMonthsAgoDate,
      },
    });

    if (m.paidTwoAgo) {
      await prisma.monthlyPayment.create({
        data: {
          clientId: client.id,
          branchId: m.branchId,
          billingYear: twoAgoYear,
          billingMonth: twoAgoMonth,
          amountLkr: m.fee,
          method: 'CASH',
          status: 'PAID',
          receiptNo: generateReceiptNumber('BLR'),
          markedByUserId: owner.id,
          paidAt: new Date(twoAgoYear, twoAgoMonth - 1, 5),
        },
      });
    }

    if (m.paidPrev) {
      await prisma.monthlyPayment.create({
        data: {
          clientId: client.id,
          branchId: m.branchId,
          billingYear: prevYear,
          billingMonth: prevMonth,
          amountLkr: m.fee,
          method: m.method,
          status: 'PAID',
          receiptNo: generateReceiptNumber('BLR'),
          markedByUserId: m.method === 'ONLINE_PAYHERE' ? null : owner.id,
          paidAt: new Date(prevYear, prevMonth - 1, 6),
        },
      });
    }

    if (m.paidCurrent) {
      await prisma.monthlyPayment.create({
        data: {
          clientId: client.id,
          branchId: m.branchId,
          billingYear: currentYear,
          billingMonth: currentMonth,
          amountLkr: m.fee,
          method: m.method,
          status: 'PAID',
          receiptNo: generateReceiptNumber('BLR'),
          markedByUserId: m.method === 'ONLINE_PAYHERE' ? null : owner.id,
          paidAt: new Date(),
        },
      });
    }
  }

  // 4. Seed Coaches, Packages & Available Date Slots
  const coach1 = await prisma.coach.create({
    data: {
      branchId: colomboBranch.id,
      name: 'Coach Ravindu Senanayake',
      specialty: 'Hypertrophy & Bodybuilding Prep',
      bio: 'IFBB Pro-certified physique coach with 9+ years transforming Sri Lankan athletes.',
      experienceYears: 9,
    },
  });

  const coach2 = await prisma.coach.create({
    data: {
      branchId: colomboBranch.id,
      name: 'Coach Shenali De Silva',
      specialty: 'HIIT, Mobility & Fat Loss',
      bio: 'Precision metabolic conditioning and strength coach tailored for busy professionals.',
      experienceYears: 6,
    },
  });

  await prisma.coachPackage.createMany({
    data: [
      {
        coachId: coach1.id,
        title: '1-on-1 Hypertrophy Master Session',
        description: 'Biomechanics audit, custom split calibration, and full supervised push/pull session.',
        sessionsCount: 1,
        durationMinutes: 75,
        priceLkr: 4500,
      },
      {
        coachId: coach1.id,
        title: '4-Week Physique Lab Protocol',
        description: '8 coached floor sessions + personalized macro & supplement blueprint.',
        sessionsCount: 8,
        durationMinutes: 60,
        priceLkr: 28000,
      },
      {
        coachId: coach2.id,
        title: 'Metabolic Burn & Core Sculpt',
        description: 'High-intensity conditioning + posture mobility session with body-comp scan.',
        sessionsCount: 1,
        durationMinutes: 60,
        priceLkr: 3800,
      },
    ],
  });

  const nextDates = [1, 2, 3, 5].map((offset) => {
    const d = new Date();
    d.setDate(d.getDate() + offset);
    return d.toISOString().slice(0, 10);
  });

  for (const dateStr of nextDates) {
    await prisma.coachSlot.createMany({
      data: [
        { coachId: coach1.id, slotDate: dateStr, startTime: '06:30', endTime: '07:45' },
        { coachId: coach1.id, slotDate: dateStr, startTime: '17:30', endTime: '18:45' },
        { coachId: coach2.id, slotDate: dateStr, startTime: '08:00', endTime: '09:00' },
        { coachId: coach2.id, slotDate: dateStr, startTime: '18:00', endTime: '19:00' },
      ],
    });
  }

  // 5. Special Gym Events
  const event1Date = new Date();
  event1Date.setDate(event1Date.getDate() + 10);
  const event2Date = new Date();
  event2Date.setDate(event2Date.getDate() + 21);

  await prisma.gymEvent.createMany({
    data: [
      {
        ownerId: owner.id,
        branchId: null, // All branches
        title: 'BODY LABS IRON CLASH 2026',
        description:
          'Annual Bench Press & Deadlift Showdown across all Body Labs branches! Cash prizes, trophy medals, and pro supplement hampers for top lifters.',
        category: 'COMPETITION',
        eventDate: event1Date,
        location: 'Body Labs Colombo Flagship — Main Iron Floor',
        maxCapacity: 120,
      },
      {
        ownerId: owner.id,
        branchId: colomboBranch.id,
        title: '90-Day Cyber Shred Challenge Kickoff',
        description:
          'InBody composition scan, live nutrition seminar, and coach pairing for our flagship 90-day body transformation challenge.',
        category: 'CHALLENGE',
        eventDate: event2Date,
        location: 'Body Labs Colombo Flagship — Studio A',
        maxCapacity: 60,
      },
    ],
  });

  console.log('Seed completed!');
  console.log('  Default Owner -> username: IsharaBody@2021 | password: 1234 (OTP-verified setup on first login)');
  console.log('  Client Paid   -> username: kasun           | password: Client@2026! (Card: BL-CMB-0001)');
  console.log('  Client Due    -> username: dilshan         | password: Client@2026! (Card: BL-CMB-0003, first-time onboarding)');
}

main()
  .catch((err) => {
    console.error('Seed failed:', err);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
