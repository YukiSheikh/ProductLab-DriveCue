@IsTest
private class DC_PanelAgentTest {
    @IsTest static void findsThisAppsAgent() {
        Id found = DC_PanelAgent.agentId();
        for (BotDefinition b : [SELECT DeveloperName FROM BotDefinition WHERE Id = :found]) Assert.areEqual('Torque', b.DeveloperName);
    }
}
