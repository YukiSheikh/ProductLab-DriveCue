/** Torque's list of what is waiting. Read only. A rep gets their own work, a manager gets the team. */
public with sharing class DC_TorqueWork {
    public class Request { @InvocableVariable(label='Question' description='What the user asked') public String question; }
    public class Response { @InvocableVariable(label='Work' description='Open cases in order of urgency, totals, and cars past due for maintenance') public String work; }
    @InvocableMethod(label='List DriveCue Work' description='Lists the open cases the user can see, most urgent first, plus cars past due for maintenance.' category='DriveCue')
    public static List<Response> run(List<Request> requests) {
        DC_Home.Board b = DC_Home.board(DC_Access.isManager()); List<String> now = new List<String>(), later = new List<String>(), out = new List<String>(); List<DC_Planner.Row> rows = b.next.clone(); rows.sort(new Soonest());
        for (DC_Planner.Row r : rows) { String x = '- ' + r.caseNumber + ', ' + r.tier + ': ' + r.summary + ' (' + r.car + (b.team.isEmpty() ? '' : ', rep: ' + r.owner) + '). '; if (r.next == 'person') now.add(x + 'A person is needed now.'); else later.add(x + (r.reachAt == null ? 'The AI is still planning it.' : r.next.capitalize() + ' ' + r.who + ' ' + DC_Torque.shopTime(r.reachAt) + '. First contact due ' + DC_Torque.shopTime(r.deadline) + '.')); }
        out.add('It is ' + DC_Torque.shopTime(Datetime.now()) + '. Open: ' + b.open + '. Waiting for a person: ' + b.person + '. Due within the hour: ' + b.soon + '. Booked: ' + b.booked + '.'); if (!now.isEmpty()) out.add('Do these first:\n' + String.join(now, '\n')); if (!later.isEmpty()) out.add('Then, in order:\n' + String.join(later, '\n'));
        for (DC_Home.Load l : b.team) out.add('Rep ' + l.name + ': ' + l.open + ' open.'); if (!b.cars.isEmpty()) { List<String> cars = new List<String>(); for (DC_Home.Car c : b.cars) cars.add('- ' + c.driver + '\'s ' + c.name + ': ' + c.why + (c.caseNumber == null ? ', no open case' : ', open case ' + c.caseNumber)); out.add('Cars past due for maintenance:\n' + String.join(cars, '\n')); }
        Response x = new Response(); x.work = String.join(out, '\n\n'); List<Response> all = new List<Response>(); for (Request q : requests) all.add(x); return all;
    }
    /** Danger first, then whoever should be contacted soonest. */
    class Soonest implements Comparator<DC_Planner.Row> { public Integer compare(DC_Planner.Row a, DC_Planner.Row b) { Boolean da = a.next == 'person' && a.alert == true, db = b.next == 'person' && b.alert == true; if (da != db) return da ? -1 : 1; Long x = a.reachAt == null ? 9999999999999L : a.reachAt.getTime(), y = b.reachAt == null ? 9999999999999L : b.reachAt.getTime(); return x < y ? -1 : x > y ? 1 : 0; } }
}