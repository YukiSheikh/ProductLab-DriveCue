/** The phone call, step by step. Takes a key press or spoken words and returns what the assistant says. No real phone line is connected. */
public with sharing class DC_Call {
    public String step = 'greeting', picked, outcome; public List<String> offered = new List<String>(), open; public Boolean stopCalls = false; public String way; public List<DC_Service.Way> ways = new List<DC_Service.Way>(); public List<String> openMobile = new List<String>(), bestMobile = new List<String>();
    String code, zone; Integer misses = 0; DC_Booking ai;
    public DC_Call(DC_Booking b, String oneTimeCode, List<String> openTimes, List<String> bestTimes, String timeZone) { ai = b; code = oneTimeCode; open = openTimes; offered = bestTimes; zone = timeZone; }
    public static String say(String t) { return Datetime.valueOfGmt(t + ':00').formatGmt('EEEE, MMMM d \'at\' h a'); }

    public String hello() { return 'Hi, this is the automated assistant from Torkit QuenchIt, calling about a service request. Is this a good time? Press 1 for yes, 2 for later, 0 for a person, or 9 to stop these calls.'; }
    String askWay(String start) { String s = start + 'How would you like your car serviced?'; for (Integer i = 0; i < ways.size(); i++) s += ' Press ' + (i + 1) + ': ' + ways[i].label.uncapitalize() + '.'; return s; }
    void take(String w) { way = w; if (w == 'mobile') { open = openMobile; offered = bestMobile; } }
    String finish(String how, String line) { step = 'done'; outcome = how; return line; }
    String miss(String line) { misses++; return misses >= 3 ? finish('person', 'Let me connect you with a person.') : line; }
    String offerLine(String start) {
        if (offered.isEmpty()) return finish('person', 'I don\'t have an open time left before your deadline. Let me connect you with a person.');
        step = 'offer'; String s = start + 'Press 1 for ' + say(offered[0]); if (offered.size() > 1) s += ', or 2 for ' + say(offered[1]);
        return s + '. Press 3 for more times, or just tell me what works.';
    }
    void next() { List<String> n = new List<String>(); Integer i = open.indexOf(offered[offered.size() - 1]); for (Integer k = i + 1; k < open.size() && n.size() < 2; k++) if (!offered.contains(open[k])) n.add(open[k]); offered = n; }
    String readBack(String t) { picked = t; step = 'confirm'; return 'You\'d like ' + say(t) + '. Press 1 to book it, or 2 to choose another time.'; }

    public String hear(String x) {
        x = x.trim();
        if (step == 'done') return 'This call has ended.';
        if (x == '0') return finish('person', 'Sure. Connecting you with a person now.');
        if (x == '9') { stopCalls = true; return finish('stopped', 'Okay, we won\'t make automated calls to this number again.'); }
        if (step == 'greeting') {
            if (x == '1') { step = 'code'; return 'Thanks. To protect your account, please enter the 4-digit code we just texted you.'; }
            if (x == '2') return finish('later', 'No problem. We\'ll try again at a better time.');
            return miss('Sorry, please press 1 for yes, 2 for later, 0 for a person, or 9 to stop these calls.');
        }
        if (step == 'code') { if (x != code) return miss('That code doesn\'t match. Please try again.'); misses = 0; if (ways.size() > 1) { step = 'way'; return askWay('Thank you. '); } if (ways.size() == 1) take(ways[0].value); return offerLine(way == 'pick_up' ? 'Thank you. Your car may not be safe to drive, so please leave it parked. We\'ll pick it up and bring it back. ' : 'Thank you. Let\'s find a time for your car. '); }
        if (step == 'way') { String w; try { w = x.isNumeric() ? (Integer.valueOf(x) >= 1 && Integer.valueOf(x) <= ways.size() ? ways[Integer.valueOf(x) - 1].value : null) : DC_Service.hearWay(x, ways); } catch (AuraHandledException e) { return finish('person', 'Let me connect you with a person who can help.'); } if (w == null) return miss(askWay('Sorry, I didn\'t catch that. ')); take(w); misses = 0; return offerLine(DC_Service.WAYS.get(w) + '. Got it. '); }
        if (step == 'confirm') { if (x == '1') return finish('booked', 'You\'re booked for ' + say(picked) + '. We\'ll text you a confirmation. Goodbye.'); if (x == '2') return offerLine('Okay. '); if (x.isNumeric()) return miss('Please press 1 to book it, or 2 to choose another time.'); }
        if (step == 'offer') { if (x == '1') return readBack(offered[0]); if (x == '2' && offered.size() > 1) return readBack(offered[1]); if (x == '3') { next(); return offerLine(''); } }
        if (x.isNumeric()) return miss('Sorry, that isn\'t one of the choices. Press 1 or 2 for a time, 3 for more times, or 0 for a person.');
        DC_Booking.Reply r = ai.understand(x, offered, open);
        if (r.kind == 'pick') return readBack(r.at_time);
        if (r.kind == 'person') return finish('person', 'Sure. Connecting you with a person now.');
        if (r.kind == 'stop') { stopCalls = true; return finish('stopped', 'Okay, we won\'t make automated calls to this number again.'); }
        if (r.kind == 'later') return finish('later', 'No problem. We\'ll try again at a better time.');
        if (r.kind == 'other_times') { next(); return offerLine('Let\'s look at other times. '); }
        return miss('Sorry, I didn\'t catch that. Which time works for you?');
    }
}
