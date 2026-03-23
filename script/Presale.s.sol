// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import "forge-std/Script.sol";
import {Presale} from "../src/Presale.sol";
import {PresaleToken} from "../src/PresaleToken.sol";

contract DeployPresale is Script {
    uint256[][3] phases;
    
    function run() external {

        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address aggregator = vm.envAddress("AGGREGATOR_ADDRESS");
        address acceptedStableCoin = vm.envAddress("ACCEPTED_STABLECOIN");
        phases[0] = [100 * 1e6, 100, block.timestamp + 1 minutes];
        phases[1] = [100 * 1e6, 10, block.timestamp + 2 minutes];
        phases[2] = [100 * 1e6, 1, block.timestamp + 3 minutes];
        // 2. Iniciar la "grabación" de transacciones para la blockchain
        vm.startBroadcast(deployerPrivateKey);

        // 3. Instanciar el contrato (aquí ocurre el despliegue)
        PresaleToken token = new PresaleToken("Presale Token", "PST", 300 * 1e6);
        console.log("Token desplegado en:", address(token));
        Presale presale = new Presale(
            phases,
            aggregator,
            block.timestamp,
            block.timestamp + 30 days,
            acceptedStableCoin,
            address(token)
        );

        console.log("Presale desplegado en:", address(presale));

        // 4. Finalizar la difusión
        vm.stopBroadcast();
    }
}