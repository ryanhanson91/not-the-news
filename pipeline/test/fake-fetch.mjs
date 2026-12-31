// Loaded with --import in the end-to-end test: answers every network call from small fixtures.
const json = v => new Response(JSON.stringify(v), { status: 200, headers: { 'content-type': 'application/json' } });
const text = v => new Response(v, { status: 200 });
const day = n => { const d = new Date(Date.now() + n * 864e5); return d.toISOString().slice(0, 10); };

globalThis.fetch = async (input) => {
  const u = String(input);
  if (u.includes('federalregister.gov')) {
    return json({ results: [
      { title: 'Medicare Program; Big New Payment Rule', agency_names: ['Health and Human Services Department', 'Centers for Medicare & Medicaid Services'], comments_close_on: day(40), effective_on: day(40), html_url: 'https://www.federalregister.gov/documents/2026/12/29/2027-00001/medicare-program', page_views: { count: 1200 }, abstract: 'CMS proposes changes to payments. More text.', document_number: '2027-00001', significant: true },
      { title: 'Airworthiness Directives; Airbus', agency_names: ['Transportation Department', 'Federal Aviation Administration'], comments_close_on: day(30), html_url: 'https://www.federalregister.gov/documents/2026/12/29/2027-00002/ad', page_views: { count: 90 }, abstract: 'An AD.', document_number: '2027-00002', significant: false },
    ] });
  }
  if (u.includes('api.congress.gov/v3/law')) return json({ bills: [] });
  if (u.includes('api.congress.gov/v3/bill')) return json({ bills: [{ type: 'HR', number: '42', title: 'The Test Act', latestAction: { actionDate: day(-1), text: 'Passed/agreed to in House: On passage Passed by voice vote.' } }] });
  if (u.includes('debt_to_penny') && u.includes('lte')) return json({ data: [{ record_date: day(-366), tot_pub_debt_out_amt: '38500000000000' }] });
  if (u.includes('debt_to_penny')) return json({ data: Array.from({ length: 30 }, (_, i) => ({ record_date: day(-1 - i), tot_pub_debt_out_amt: String(41e12 - i * 1e10), debt_held_public_amt: '33000000000000', intragov_hold_amt: '8000000000000' })) });
  if (u.includes('interest_expense')) return json({ data: Array.from({ length: 12 }, (_, i) => ({ expense_catg_desc: i < 8 ? 'INTEREST EXPENSE ON PUBLIC ISSUES' : 'INTEREST EXPENSE ON GOVT ACCOUNT SERIES', fytd_expense_amt: '100000000000' })) });
  if (u.includes('usaspending.gov')) return json(Array.from({ length: 56 }, (_, i) => ({ code: 'S' + i, name: 'State ' + i, amount: 1e9 * (i + 1) })));
  if (u.includes('voteview.com')) {
    const h = u.includes('/H');
    let csv = 'congress,chamber,state_abbrev,district_code,party_code,bioname,bioguide_id,nominate_dim1,nominate_number_of_votes\n';
    const n = h ? 440 : 100;
    for (let i = 0; i < n; i++) csv += `119,${h ? 'House' : 'Senate'},MN,${i % 8},${i % 2 ? 100 : 200},"MEMBER, Test ${i}",X${h ? 'H' : 'S'}${i},${i % 2 ? -0.4 : 0.5},500\n`;
    csv += '119,President,USA,0,200,"TRUMP, Donald John",T000000,0.403,10\n';
    return text(csv);
  }
  if (u.includes('factchecktools')) return json({ claims: [{ text: 'A viral claim about Congress', claimant: 'Viral post', claimDate: new Date().toISOString(), claimReview: [{ url: 'https://www.politifact.com/x', textualRating: 'False', title: 'There is no record of this.', publisher: { name: 'PolitiFact' }, reviewDate: new Date().toISOString() }] }] });
  if (u.includes('wp-json')) return json([{ id: 9, date: new Date().toISOString(), link: 'https://www.cityofalbertlea.org/council-test/', title: { rendered: 'Council approves new fees' }, excerpt: { rendered: '<p>The council approved fees.</p>' } }]);
  if (u.includes('civicclerk')) return json({ value: [] });
  // Viral feeds and anything else: an empty feed.
  return text('<rss><channel></channel></rss>');
};
