/** Torque, the DriveCue assistant. Agentforce reads and prepares. Nothing changes until a person presses Approve, and every rule is checked again then. */
public with sharing class DC_Torque {
    static final Integer GOOD_FOR = 60;     // minutes a prepared action stays usable
    static final String SHOP_ZONE = 'America/Chicago';     // Torque says every time in the shop's time zone
    static final Set<String> SKIP = new Set<String>{ 'the', 'case', 'car', 'cars', 'and', 'for', 'about', 'with', 'who', 'has', 'family', 'customer', 'number' };
    /** Talks to the Torque agent only. Tests replace this. */
    public virtual class Line {
        public virtual Map<String, Object> send(String message, String session) {
            Invocable.Action a = Invocable.Action.createCustomAction('generateAiAgentResponse', 'Torque'); a.setInvocationParameter('userMessage', message); if (session != null) a.setInvocationParameter('sessionId', session);
            Invocable.Action.Result r = a.invoke()[0]; return r.isSuccess() ? r.getOutputParameters() : null;
        }
    }
    @TestVisible static Line agent = new Line();
    public class Ready { @AuraEnabled public String id, label; }
    public class Reply { @AuraEnabled public String text, session; @AuraEnabled public List<Ready> actions = new List<Ready>(); }

    @AuraEnabled public static Reply ask(String message, String session, Id caseId) {
        if (String.isBlank(message)) throw DC_Access.problem('Type a question for Torque first.'); Datetime began = Datetime.now().addSeconds(-1); String text = message.trim().left(1000), code = String.valueOf(100000 + Math.mod(Math.abs(Crypto.getRandomInteger()), 900000));
        if (caseId != null) { DC_Access.check(caseId); text = '(On screen now: case ' + [SELECT CaseNumber FROM Case WHERE Id = :caseId].CaseNumber + ')\n' + text; }
        // The code ties an Approve button to this exact message, so it never shows up in another chat.
        text = '(Message code: ' + code + ')\n' + text; Map<String, Object> out; try { out = agent.send(text, String.isBlank(session) ? null : session); } catch (Exception e) { out = null; }
        Reply r = new Reply(); r.text = out == null ? null : words(String.valueOf(out.get('agentResponse'))); if (String.isBlank(r.text)) throw DC_Access.problem('Torque can\'t answer right now. Try again in a few minutes. The rest of the app still works.');
        r.session = String.valueOf(out.get('sessionId'));
        for (DC_Torque_Action__c a : [SELECT Id, DC_Label__c FROM DC_Torque_Action__c WHERE CreatedById = :UserInfo.getUserId() AND DC_Status__c = 'Prepared' AND DC_Code__c = :code AND CreatedDate >= :began WITH SYSTEM_MODE ORDER BY CreatedDate LIMIT 3]) { Ready x = new Ready(); x.id = a.Id; x.label = a.DC_Label__c; r.actions.add(x); }
        return r;
    }
    static String words(String raw) { try { Object v = ((Map<String, Object>) JSON.deserializeUntyped(raw)).get('value'); return v == null ? null : String.valueOf(v); } catch (Exception e) { return raw == 'null' ? null : raw; } }

    /** The user's open cases that match a case number, or words such as "Grace brakes". Reps only ever match their own. */
    public static List<DC_Planner.Row> find(String about) {
        List<DC_Planner.Row> rows = DC_Planner.dayFor(DC_Access.isManager()), hits = new List<DC_Planner.Row>(); if (String.isBlank(about)) return hits;
        String digits = about.replaceAll('[^0-9]', ''); if (digits.length() > 1) { for (DC_Planner.Row r : rows) if (r.caseNumber.endsWith(digits)) hits.add(r); return hits; }
        Map<Id, String> reporter = new Map<Id, String>(); Set<Id> ids = new Set<Id>(); for (DC_Planner.Row r : rows) ids.add(r.id); for (Case c : [SELECT Id, Contact.Name FROM Case WHERE Id IN :ids]) reporter.put(c.Id, c.Contact.Name);
        Integer best = 0;
        for (DC_Planner.Row r : rows) {
            String text = (r.who + ' ' + reporter.get(r.id) + ' ' + r.car + ' ' + r.summary + ' ' + r.message).toLowerCase(); Integer score = 0;
            for (String t : about.toLowerCase().replaceAll('\'s\\b', '').split('[^a-z]+')) if (t.length() > 2 && !SKIP.contains(t) && Pattern.compile('\\b' + t).matcher(text).find()) score++;
            if (score > best) { best = score; hits.clear(); } if (score > 0 && score == best) hits.add(r);
        }
        return hits;
    }
    /** What to tell the agent when the words match no case, or more than one. Null when exactly one matches. */
    public static String unsure(List<DC_Planner.Row> hits, String about) {
        if (hits.size() == 1) return null; if (hits.isEmpty()) return 'No open case that this user can see matches "' + about + '". Say so and ask for the case number.';
        List<String> out = new List<String>(); for (DC_Planner.Row r : hits) out.add('- ' + r.caseNumber + ': ' + r.summary + ' (' + r.car + ')'); return 'More than one case matches. Ask which one they mean:\n' + String.join(out, '\n');
    }
    public static Contact contactFor(DC_Planner.Row r) { List<Contact> k = [SELECT Id, Description, DC_Time_Zone__c FROM Contact WHERE FirstName = :r.who AND AccountId IN (SELECT AccountId FROM Case WHERE Id = :r.id) LIMIT 1]; return k.isEmpty() ? null : k[0]; }
    public static Boolean canBook(DC_Planner.Row r) { return r.next == 'call' || r.next == 'text'; }
    public static List<String> openTimes(DC_Planner.Row r) { Contact k = canBook(r) ? contactFor(r) : null; return k == null ? new List<String>() : DC_Booking.openTimes(Datetime.now(), k.DC_Time_Zone__c, r.tier, DC_CaseService.taken(r.place)); }
    public static String shopTime(Datetime t) { return t?.format('EEEE h:mm a', SHOP_ZONE); }
    public static String nice(String t) { return Datetime.valueOfGmt(t + ':00').formatGmt('EEEE, MMM d, h a'); }

    /** Saves a prepared action and says what happened, for the agent to pass on. Changes nothing else. */
    public static String prepare(String kind, String about, String detail, String code) {
        if (code == null || !Pattern.matches('\\d{6}', code)) return 'Not prepared. Pass the message code from the latest user message, then try once more.';
        String ref, label; detail = detail == null ? '' : detail.trim().left(250);
        if (kind == 'open_maintenance') {
            List<DC_Home.Car> cars = new List<DC_Home.Car>(); String text = about == null ? '' : about.toLowerCase(); for (DC_Home.Car c : DC_Home.pastDue()) if (text.contains(c.name.toLowerCase()) || (c.driver != null && text.contains(c.driver.toLowerCase()))) cars.add(c);
            if (cars.size() != 1) return 'Not prepared. ' + (cars.isEmpty() ? 'No past due car matches.' : 'More than one past due car matches. Ask which one.'); if (cars[0].caseNumber != null) return 'Not prepared. That car already has open case ' + cars[0].caseNumber + '.';
            ref = cars[0].name + ' / ' + cars[0].driver; label = 'Open a maintenance case for ' + cars[0].driver + '\'s ' + cars[0].name;
        } else {
            List<DC_Planner.Row> hits = find(about); String no = unsure(hits, about); if (no != null) return 'Not prepared. ' + no; DC_Planner.Row r = hits[0]; ref = r.id;
            if (kind == 'book') { if (!canBook(r)) return 'Not prepared. This case is ' + (r.next == 'booked' ? 'already booked.' : 'waiting for a person, so no times are offered.'); if (!openTimes(r).contains(detail)) return 'Not prepared. That time is not open. Offer one of the open times.'; label = 'Book ' + r.who + ' for ' + nice(detail); }
            else if (kind == 'shop_update') { if (r.stage == null) return 'Not prepared. No repair is in progress on this case.'; if (detail == '') return 'Not prepared. Ask what happened in the shop.'; label = 'Update the customer on case ' + r.caseNumber + ': "' + detail.left(150) + '"'; }
            else if (kind == 'no_answer') { if (!canBook(r)) return 'Not prepared. No call or text is planned on this case.'; label = 'Log no answer from ' + r.who + ' and plan the next try'; }
            else if (kind == 'move_case') { if (!DC_Access.isManager()) return 'Not prepared. Only a manager can move a case.'; DC_Planner.Choice to; for (DC_Planner.Choice c : DC_Planner.me().reps) if (detail != '' && c.label.containsIgnoreCase(detail)) to = c; if (to == null) return 'Not prepared. No one on the team has that name.'; if (to.value == r.ownerId) return 'Not prepared. ' + to.label + ' already has this case.'; detail = to.value; label = 'Move case ' + r.caseNumber + ' to ' + to.label; }
            else return 'Not prepared. Torque cannot do that.';
        }
        insert as system new DC_Torque_Action__c(DC_Kind__c = kind, DC_Ref__c = ref, DC_Detail__c = detail, DC_Label__c = label.left(255), DC_Code__c = code, DC_Status__c = 'Prepared'); return 'Prepared, not done yet. An Approve button now shows under your reply: ' + label + '. Tell the user to check it and press Approve.';
    }
    /** A person pressed Approve. Each step runs through the same checks as the app's own buttons. */
    @AuraEnabled public static String approve(Id actionId) {
        Datetime oldest = Datetime.now().addMinutes(-GOOD_FOR); List<DC_Torque_Action__c> found = [SELECT Id, DC_Kind__c, DC_Ref__c, DC_Detail__c FROM DC_Torque_Action__c WHERE Id = :actionId AND CreatedById = :UserInfo.getUserId() AND DC_Status__c = 'Prepared' AND CreatedDate >= :oldest WITH SYSTEM_MODE FOR UPDATE];
        if (found.isEmpty()) throw DC_Access.problem('That suggestion has expired or was already used. Ask Torque again.'); DC_Torque_Action__c a = found[0]; String done;
        if (a.DC_Kind__c == 'open_maintenance') done = DC_Insight.approve('open_maintenance', a.DC_Ref__c, null);
        else {
            DC_Planner.Row r; for (DC_Planner.Row x : DC_Planner.dayFor(DC_Access.isManager())) if (x.id == a.DC_Ref__c) r = x; if (r == null) throw DC_Access.problem('That case is closed or belongs to someone else now.');
            if ((a.DC_Kind__c == 'book' || a.DC_Kind__c == 'no_answer') && !canBook(r)) throw DC_Access.problem('This case has moved on since Torque suggested that.');
            if (a.DC_Kind__c == 'book') done = DC_Planner.book(r.id, a.DC_Detail__c); else if (a.DC_Kind__c == 'no_answer') done = DC_Calendar.noAnswer(r.id); else if (a.DC_Kind__c == 'move_case') done = DC_Planner.reassign(r.id, a.DC_Detail__c); else done = 'The customer now sees: ' + DC_Service.shopNote(r.id, a.DC_Detail__c).message;
        }
        a.DC_Status__c = 'Approved'; update as system a; return done;
    }
}
